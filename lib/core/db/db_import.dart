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

    final owner = ownerId ?? 1;
    final now = _nowStamp();
    final date = dt != null ? _sqlDate(dt) : null;
    final time = dt != null ? _sqlTime(dt) : null;
    final (interval, prof, prof2) = _encodeProfile(d.samples);
    final prof4 = _encodeProfile4(d.samples);
    final o2 = d.gasmixes.isNotEmpty ? d.gasmixes.first.o2 * 100 : null;
    // Avg depth: the device's or, if missing, computed from the samples.
    final avgDepth = d.avgDepth ?? _avgSampleDepth(d.samples);
    // Sample temperatures: minimum (Watertemp) and average (PandiveAvgTemp).
    final temps = [for (final s in d.samples) if (s.temp != null) s.temp!];
    final minTemp = d.tempMin ?? _min(temps), avgTemp = _avg(temps);

    _db.execute(
      'INSERT INTO Logbook (Number, Divedate, Entrytime, DiverID, UUID, Updated, '
      'Status, Depth, DepthAvg, Divetime, Watertemp, PandiveAvgTemp, Computer, '
      'O2, ProfileInt, Profile, Profile2, Profile4, Deco) '
      'VALUES (?,?,?,?,?,?,1,?,?,?,?,?,?,?,?,?,?,?,?)',
      [
        nextDiveNumber(), date, time, owner, _uuid(), now,
        d.maxDepth, avgDepth,
        d.divetimeSec != null ? d.divetimeSec! / 60.0 : null,
        minTemp, avgTemp, computer, o2, interval, prof, prof2, prof4,
        _decoFlag(prof4),
      ],
    );
    final id = _db.lastInsertRowId;
    clearDiveAssoc(id); // avoids inheriting cylinders/gas from a reused ID
    if (d.fingerprint.isNotEmpty) {
      _db.execute('UPDATE Logbook SET PandiveFp=? WHERE ID=?', [d.fingerprint, id]);
    }

    for (var i = 0; i < d.gasmixes.length; i++) {
      final g = d.gasmixes[i];
      _db.execute(
        'INSERT INTO Tank (LogID, TankID, SortOrd, O2, He, UUID, Updated) '
        'VALUES (?,?,?,?,?,?,?)',
        [id, i, i, g.o2 * 100, g.he * 100, _uuid(), now],
      );
    }
    // Gas per sample (if the computer logged mix switches).
    _storeGasPerSample(id, d.samples);
    storeSampleExtra(id, d.samples);
    linkSurfint(id);
    return true;
  }
}
