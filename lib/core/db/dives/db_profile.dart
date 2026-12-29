part of '../divemate_db.dart';

/// Dive profile decode (ported from divemate-cli/db.py).
extension DivemateDbProfile on DivemateDb {
  /// Depth (+ temperature) profile of a dive.
  ///
  ///  - `Profile`: depth, 12-char records, first 4 = decimetres.
  ///  - `Profile2`: temperature, 11-char records, first 4 = centi-°C;
  ///    0 = no sample.
  ///  - `ProfileInt`: sample interval in seconds.
  DiveProfile? diveProfile(int logId) {
    final rows = _db.select(
      'SELECT ProfileInt, Profile, Profile2, Profile4 FROM Logbook WHERE ID = ?',
      [logId],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    final interval = (r['ProfileInt'] as int?) ?? 0;
    final prof = _str(r['Profile']) ?? '';
    if (interval <= 0 || prof.length < 12 || prof.length % 12 != 0) return null;

    final depths = <double>[];
    for (var i = 0; i < prof.length; i += 12) {
      final d = int.tryParse(prof.substring(i, i + 4)) ?? 0;
      depths.add(d / 10.0);
    }
    final times = [
      for (var i = 0; i < depths.length; i++) i * interval / 60.0,
    ];

    final temps = List<double?>.filled(depths.length, null);
    final p2 = _str(r['Profile2']) ?? '';
    if (p2.isNotEmpty &&
        p2.length % 11 == 0 &&
        p2.length ~/ 11 == depths.length) {
      for (var i = 0, k = 0; i < p2.length; i += 11, k++) {
        final v = int.tryParse(p2.substring(i, i + 4)) ?? 0;
        if (v != 0 && v > -500 && v < 6000) temps[k] = v / 100.0;
      }
    }

    // Profile4 (9 chars/sample = NDL/TTS/stop + ceiling), DiveMate format.
    // Out of deco: a==b==NDL, c=0. In deco: c=ceiling(m), a=TTS, b=stop(min).
    final ceiling = List<double>.filled(depths.length, 0);
    final ndl = List<int?>.filled(depths.length, null);
    final tts = List<int?>.filled(depths.length, null);
    final p4 = _str(r['Profile4']) ?? '';
    if (p4.length % 9 == 0 && p4.length ~/ 9 == depths.length) {
      for (var i = 0, k = 0; i < p4.length; i += 9, k++) {
        final a = int.tryParse(p4.substring(i, i + 3)) ?? 0;
        final c = int.tryParse(p4.substring(i + 6, i + 9)) ?? 0;
        ceiling[k] = c.toDouble();
        if (c > 0) {
          tts[k] = a;
        } else {
          ndl[k] = a;
        }
      }
    }

    final ex = sampleExtra(logId, depths.length);
    return DiveProfile(
      intervalSeconds: interval,
      timesMinutes: times,
      depths: depths,
      temps: temps,
      ceiling: ceiling,
      ndl: ndl,
      tts: tts,
      ppo2: ex.ppo2,
      cns: ex.cns,
      pressure: ex.pressure,
      rbt: ex.rbt,
    );
  }

  /// The per-sample JSON that [table] holds for a dive, decoded. Null if there
  /// is none, this file lacks the table, or it isn't valid JSON.
  Object? _sampleJson(String table, int diveId) {
    if (!_hasTable(table)) return null;
    final r = _db.select('SELECT Json FROM $table WHERE DiveId = ?', [diveId]);
    final json = r.isEmpty ? null : _str(r.first['Json']);
    if (json == null) return null;
    try {
      return jsonDecode(json) as Object?;
    } on FormatException {
      return null;
    }
  }

  /// Extra per-sample parameters (ppo2/cns/pressure/rbt) from PandiveSampleExtra,
  /// aligned to [n] samples (lists of nulls if there is no data).
  ({List<double?> ppo2, List<double?> cns, List<double?> pressure, List<int?> rbt})
      sampleExtra(int id, int n) {
    final res = (
      ppo2: List<double?>.filled(n, null),
      cns: List<double?>.filled(n, null),
      pressure: List<double?>.filled(n, null),
      rbt: List<int?>.filled(n, null),
    );
    final json = _sampleJson('PandiveSampleExtra', id);
    if (json is! Map<String, dynamic>) return res;
    void fill<T extends num>(
        String key, List<T?> out, T Function(num) convert) {
      final values = json[key] as List<dynamic>? ?? const [];
      for (var i = 0; i < n && i < values.length; i++) {
        final v = values[i] as num?;
        if (v != null) out[i] = convert(v);
      }
    }

    fill('ppo2', res.ppo2, (v) => v.toDouble());
    fill('cns', res.cns, (v) => v.toDouble());
    fill('pressure', res.pressure, (v) => v.toDouble());
    fill('rbt', res.rbt, (v) => v.toInt());
    return res;
  }

  /// Stores extra per-sample parameters (ppo2/cns/pressure/rbt) in
  /// PandiveSampleExtra, only if some sample carries them.
  void storeSampleExtra(int id, List<DiveSample> ss) {
    if (!ss.any((s) =>
        s.ppo2 != null || s.cns != null || s.pressure != null || s.rbt != null)) {
      return;
    }
    _db.execute(
      'INSERT OR REPLACE INTO PandiveSampleExtra (DiveId, Json) VALUES (?,?)',
      [
        id,
        jsonEncode({
          'ppo2': [for (final s in ss) s.ppo2],
          'cns': [for (final s in ss) s.cns],
          'pressure': [for (final s in ss) s.pressure],
          'rbt': [for (final s in ss) s.rbt],
        }),
      ],
    );
  }

  /// Persisted average temp (own column `PandiveAvgTemp`), or null.
  double? diveAvgTemp(int logId) =>
      _temp(_logbookValue(logId, 'PandiveAvgTemp'));

  /// Works out and stores the figures that dives lack but can be derived from
  /// their own data. In order: the RMV needs the average depth.
  void fillMissingFigures() => inTransaction(() {
        fillMissingAvgDepth();
        fillMissingTemps();
        fillMissingRmv();
      });

  /// Fills average temp (`PandiveAvgTemp`) and minimum (`Watertemp`, if missing or
  /// sentinel) from the temperature profile. Returns how many were updated.
  int fillMissingTemps() {
    final rows = _db.select(
      'SELECT ID FROM Logbook WHERE ${_live()} '
      "AND ProfileInt > 0 AND Profile2 IS NOT NULL AND Profile2 <> '' "
      'AND PandiveAvgTemp IS NULL',
    );
    var n = 0;
    final now = _nowStamp();
    for (final r in rows) {
      final id = r['ID'] as int;
      final p = diveProfile(id);
      if (p == null) continue;
      final ts = p.temps.whereType<double>();
      if (ts.isEmpty) continue;
      final minT = _min(ts), avgT = _avg(ts);
      _db.execute(
        'UPDATE Logbook SET PandiveAvgTemp=?, Watertemp=CASE WHEN Watertemp '
        'IS NULL OR Watertemp<=-50 OR Watertemp>=60 THEN ? ELSE Watertemp END, '
        'Updated=? WHERE ID=?',
        [avgT, minT, now, id],
      );
      n++;
    }
    return n;
  }

  /// Fills `DepthAvg` (avg depth) from the profile on dives that
  /// lack it, so it gets persisted (and exportable to DiveMate: its SAC is
  /// derived from DepthAvg + pressures + time). Returns how many were updated.
  int fillMissingAvgDepth() {
    final rows = _db.select(
      'SELECT ID FROM Logbook WHERE ${_live()} '
      "AND (DepthAvg IS NULL OR DepthAvg = 0) AND ProfileInt > 0 "
      "AND Profile IS NOT NULL AND Profile <> ''",
    );
    var n = 0;
    final now = _nowStamp();
    for (final r in rows) {
      final id = r['ID'] as int;
      final p = diveProfile(id);
      if (p == null || p.isEmpty) continue;
      final avg = _avg(p.depths.where((d) => d > 0));
      if (avg == null) continue;
      _db.execute('UPDATE Logbook SET DepthAvg = ?, Updated = ? WHERE ID = ?',
          [avg, now, id]);
      n++;
    }
    return n;
  }
}
