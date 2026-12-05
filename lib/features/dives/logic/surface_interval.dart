/// Surface interval of a dive for the UI: the one stored in Logbook.Surfint
/// or, when empty, the gap since the end of the previous dive.
library;

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/surface_interval.dart';

export 'package:pandive/core/surface_interval.dart';

/// Surface interval of [dive] in minutes (stored, else computed), or null
/// when there is no previous dive or the dates are missing.
int? surfaceIntervalMinutes(DivemateDb db, Dive dive) {
  final stored = parseSurfint(dive.surfaceInterval);
  if (stored != null) return stored;
  final prev = db.previousDive(dive.id);
  return prev == null ? null : gapMinutes(prev, dive);
}

/// Readable interval: "42 min", "3 h 36 min", "6 d 23 h".
String formatInterval(int minutes) {
  final d = minutes ~/ 1440, h = (minutes % 1440) ~/ 60, m = minutes % 60;
  if (d > 0) return '$d d $h h';
  if (h > 0) return '$h h ${m.toString().padLeft(2, '0')} min';
  return '$m min';
}
