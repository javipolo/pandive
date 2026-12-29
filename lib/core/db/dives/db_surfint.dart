part of '../divemate_db.dart';

/// Surface interval on import: always relative to the dives in the logbook
/// (a dive left out of an import, like a 2-minute bounce, doesn't count).
extension DivemateDbSurfint on DivemateDb {
  void setSurfaceInterval(int id, int minutes) =>
      updateDive(id, {'Surfint': formatSurfint(minutes)});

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
      if (gap != null) setSurfaceInterval(id, gap);
    }
    final next = nextDive(id);
    final stored = parseSurfint(next?.surfaceInterval);
    if (next == null || stored == null || prev == null) return;
    final fromPrev = gapMinutes(prev, next);
    if (fromPrev == null || (stored - fromPrev).abs() > 1) return;
    final gap = gapMinutes(dive, next);
    if (gap != null) setSurfaceInterval(next.id, gap);
  }
}
