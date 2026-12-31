part of '../divemate_db.dart';

/// Dive trips: group dives (column `PandiveTripId`) and store the
/// trip buddies (`PandiveTripBuddy`). Pandive's own tables/column.
extension DivemateDbTrips on DivemateDb {
  bool get _hasTrips => _hasColumn('Logbook', 'PandiveTripId');

  List<Trip> listTrips() {
    if (!_hasTrips) return const [];
    final rows = _db.select(
      'SELECT T.Id, T.Name, COUNT(L.ID) dives, '
      '  (SELECT COUNT(*) FROM PandiveTripBuddy B WHERE B.TripId = T.Id) buds, '
      '  MIN(L.Divedate) first, MAX(L.Divedate) last '
      'FROM PandiveTrip T '
      'LEFT JOIN Logbook L ON L.PandiveTripId = T.Id AND ${_live('L')} '
      'GROUP BY T.Id ORDER BY last DESC, T.Name COLLATE NOCASE',
    );
    return [
      for (final r in rows)
        Trip(
          id: r['Id'] as int,
          name: _str(r['Name']) ?? '—',
          diveCount: (r['dives'] as int?) ?? 0,
          buddyCount: (r['buds'] as int?) ?? 0,
          firstDate: _parseDate(_str(r['first']), null),
          lastDate: _parseDate(_str(r['last']), null),
        ),
    ];
  }

  /// Name of the trip the dive belongs to, or null.
  String? tripNameForDive(int diveId) {
    if (!_hasTrips) return null;
    final r = _db.select(
        'SELECT T.Name n FROM Logbook L '
        'JOIN PandiveTrip T ON T.Id = L.PandiveTripId WHERE L.ID = ?',
        [diveId]);
    return r.isEmpty ? null : _str(r.first['n']);
  }

  int createTrip(String name) {
    _db.execute('INSERT INTO PandiveTrip (Name, Updated) VALUES (?, ?)',
        [name.trim(), _nowStamp()]);
    return _db.lastInsertRowId;
  }

  void renameTrip(int id, String name) => _db.execute(
      'UPDATE PandiveTrip SET Name = ?, Updated = ? WHERE Id = ?',
      [name.trim(), _nowStamp(), id]);

  void deleteTrip(int id) => inTransaction(() {
        _db.execute('UPDATE Logbook SET PandiveTripId = NULL, Updated = ? '
            'WHERE PandiveTripId = ?', [_nowStamp(), id]);
        _db.execute('DELETE FROM PandiveTripBuddy WHERE TripId = ?', [id]);
        _db.execute('DELETE FROM PandiveTrip WHERE Id = ?', [id]);
      });

  void assignDivesToTrip(int? tripId, Iterable<int> diveIds) {
    final ids = diveIds.toList();
    if (ids.isEmpty) return;
    _db.execute(
        'UPDATE Logbook SET PandiveTripId = ?, Updated = ? '
        'WHERE ID IN (${ids.join(',')})',
        [tripId, _nowStamp()]);
  }

  List<Dive> listDivesByTrip(int tripId) =>
      _divesWhere('L.PandiveTripId = ?', [tripId]);

  List<Buddy> tripBuddies(int tripId) {
    if (!_hasTable('PandiveTripBuddy')) return const [];
    final rows = _db.select(
      'SELECT B.ID, B.FirstName, B.LastName FROM Buddy B '
      'JOIN PandiveTripBuddy P ON P.BuddyId = B.ID WHERE P.TripId = ?',
      [tripId],
    );
    return [
      for (final r in rows) Buddy(id: r['ID'] as int, name: _buddyName(r)),
    ]..sort((a, b) => compareFold(a.name, b.name));
  }

  void setTripBuddies(int tripId, Iterable<int> buddyIds) => inTransaction(() {
        _db.execute('DELETE FROM PandiveTripBuddy WHERE TripId = ?', [tripId]);
        for (final b in buddyIds.toSet()) {
          _db.execute(
              'INSERT INTO PandiveTripBuddy (TripId, BuddyId) VALUES (?, ?)',
              [tripId, b]);
        }
      });
}
