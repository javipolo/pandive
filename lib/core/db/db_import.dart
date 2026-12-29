part of 'divemate_db.dart';

/// Import of dives downloaded from the computer into DiveMate format.
extension DivemateDbImport on DivemateDb {
  /// Fingerprint of the last dive imported from [deviceId] (or null).
  String? fingerprintFor(String deviceId) {
    final r = _db.select(
        'SELECT Fingerprint FROM PandiveSync WHERE DeviceId = ?', [deviceId]);
    return r.isEmpty ? null : r.first['Fingerprint'] as String?;
  }

  /// Stores the fingerprint of [deviceId]. INSERT OR REPLACE, not an upsert:
  /// the DO UPDATE branch fires the last-write trigger under ABORT, which
  /// overrides the trigger's own OR REPLACE and fails on PandiveMeta.Key.
  void setFingerprintFor(String deviceId, String fingerprint) {
    _db.execute(
      'INSERT OR REPLACE INTO PandiveSync (DeviceId, Fingerprint, Updated) '
      'VALUES (?,?,?)',
      [deviceId, fingerprint, _nowStamp()],
    );
  }

  /// Is there already a (non-deleted) owner dive at that date/time? (dedupe).
  /// Ignores deleted ones (Status=2) so a deleted dive can be re-downloaded.
  bool hasDiveAt(DateTime dt) {
    return _db.select(
        'SELECT 1 FROM Logbook WHERE ${_live()} '
        'AND Divedate = ? AND Entrytime = ? LIMIT 1',
        [_sqlDate(dt), _sqlTime(dt)]).isNotEmpty;
  }

  /// Dives (live, owner's) of a day: id, time, max depth and
  /// duration (min). To dedupe imports without a time (SSI CSV).
  List<({int id, String? time, double? depth, double? minutes})> divesOnDay(
      DateTime day) {
    final rows = _db.select(
        'SELECT ID, Entrytime, Depth, Divetime FROM Logbook '
        'WHERE ${_live()} AND Divedate = ? ORDER BY Entrytime',
        [_sqlDate(day)]);
    return [
      for (final r in rows)
        (
          id: r['ID'] as int,
          time: r['Entrytime'] as String?,
          depth: (r['Depth'] as num?)?.toDouble(),
          minutes: (r['Divetime'] as num?)?.toDouble(),
        ),
    ];
  }

  /// Imports a downloaded dive. Returns true if inserted, false if it already
  /// existed (dedupe by date/time). Writes the profile in DiveMate format.
  bool importDownloaded(DownloadedDive d, {String? computer}) {
    final dt = d.datetime;
    if (dt != null && hasDiveAt(dt)) return false;

    final (interval, prof, prof2) = _encodeProfile(d.samples);
    final prof4 = _encodeProfile4(d.samples);
    // Sample temperatures: minimum (Watertemp) and average (PandiveAvgTemp).
    final temps = [for (final s in d.samples) ?s.temp];
    final id = _insertDive(dt, {
      'Depth': d.maxDepth,
      // The device's or, if missing, computed from the samples.
      'DepthAvg': d.avgDepth ?? _avgSampleDepth(d.samples),
      'Divetime': d.divetimeSec != null ? d.divetimeSec! / 60.0 : null,
      'Watertemp': d.tempMin ?? _min(temps),
      'PandiveAvgTemp': _avg(temps),
      'Computer': computer,
      'O2': d.gasmixes.isNotEmpty ? d.gasmixes.first.o2 * 100 : null,
      'ProfileInt': interval,
      'Profile': prof,
      'Profile2': prof2,
      'Profile4': prof4,
      'Deco': _decoFlag(prof4),
      'PandiveFp': d.fingerprint.isEmpty ? null : d.fingerprint,
    });

    for (var i = 0; i < d.gasmixes.length; i++) {
      final g = d.gasmixes[i];
      _db.execute(
        'INSERT INTO Tank (LogID, TankID, SortOrd, O2, He, UUID, Updated) '
        'VALUES (?,?,?,?,?,?,?)',
        [id, i, i, g.o2 * 100, g.he * 100, _uuid(), _nowStamp()],
      );
    }
    // Gas per sample (if the computer logged mix switches).
    _storeGasPerSample(id, d.samples);
    storeSampleExtra(id, d.samples);
    linkSurfint(id);
    return true;
  }
}
