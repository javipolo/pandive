part of 'divemate_db.dart';

/// Surface interval on import: always relative to the dives in the logbook
/// (a dive left out of an import, like a 2-minute bounce, doesn't count).
extension DivemateDbSurfint on DivemateDb {
  /// The owner's dive right after [id] in time (not deleted), or null.
  Dive? nextDive(int id) {
    final owner = ownerId;
    final rows = _db.select(
      'SELECT ${DivemateDbQueries._diveColumns} FROM Logbook L, '
      "(SELECT Divedate || ' ' || IFNULL(Entrytime, '') k FROM Logbook "
      'WHERE ID = ?) C '
      'WHERE (Status IS NULL OR Status != 2) AND ID != ? '
      "AND (L.Divedate || ' ' || IFNULL(L.Entrytime, '')) > C.k "
      '${owner != null ? 'AND DiverID = ? ' : ''}'
      'ORDER BY Divedate, Entrytime LIMIT 1',
      [id, id, ?owner],
    );
    if (rows.isEmpty) return null;
    return _diveFromRow(rows.first);
  }

  /// After inserting dive [id]: sets its Surfint from the previous dive in
  /// the logbook (if empty) and, if the next dive's Surfint was counted from
  /// that same previous dive, recounts it from [id] (the new dive now sits in
  /// between). Order-independent, so a batch can come newest first. Values
  /// that don't match the logbook (e.g. counted from a dive never imported)
  /// are left alone.
  void linkSurfint(int id) {
    final dive = getDive(id);
    if (dive == null) return;
    final prev = previousDive(id);
    if (parseSurfint(dive.surfaceInterval) == null && prev != null) {
      final gap = gapMinutes(prev, dive);
      if (gap != null) updateDive(id, {'Surfint': formatSurfint(gap)});
    }
    final next = nextDive(id);
    final stored = parseSurfint(next?.surfaceInterval);
    if (next == null || stored == null || prev == null) return;
    final fromPrev = gapMinutes(prev, next);
    if (fromPrev == null || (stored - fromPrev).abs() > 1) return;
    final gap = gapMinutes(dive, next);
    if (gap != null) updateDive(next.id, {'Surfint': formatSurfint(gap)});
  }
}
