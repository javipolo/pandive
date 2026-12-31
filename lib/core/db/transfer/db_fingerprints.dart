part of '../divemate_db.dart';

/// Where the download from each dive computer got to: a computer's fingerprint
/// is that of the last dive taken from it, and the next download stops there.
extension DivemateDbFingerprints on DivemateDb {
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

  /// Computer fingerprint stored for a dive (or null).
  String? diveFingerprint(int id) => _str(_logbookValue(id, 'PandiveFp'));

  /// Goes back to when [diveId] was the last dive downloaded: the next download
  /// starts after it (from the first dive if it has no fingerprint) and all
  /// later owner dives are deleted. For testing downloads.
  void rewindDownloadsTo(int diveId, String deviceId) => inTransaction(() {
        final date = getDive(diveId)?.date;
        if (date == null) return;
        deleteDives([
          for (final e in listDives())
            if (e.date?.isAfter(date) ?? false) e.id,
        ]);
        setFingerprintFor(deviceId, diveFingerprint(diveId) ?? '');
      });
}
