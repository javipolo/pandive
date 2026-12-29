part of 'divemate_db.dart';

/// Per-dive fingerprint and "sync point" utility (debug/testing).
extension DivemateDbSync on DivemateDb {
  /// Computer fingerprint stored for a dive (or null).
  String? diveFingerprint(int id) => _str(_logbookValue(id, 'PandiveFp'));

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

  /// Sets the sync point at [diveId] (its fingerprint, or empty if it has none)
  /// and deletes (Status=2) all later owner dives.
  void setSyncPoint(int diveId, String deviceId) {
    final d = getDive(diveId);
    if (d?.date == null) return;
    final newer = [
      for (final e in listDives())
        if (e.date != null && e.date!.isAfter(d!.date!)) e.id,
    ];
    deleteDives(newer);
    setFingerprintFor(deviceId, diveFingerprint(diveId) ?? '');
  }
}
