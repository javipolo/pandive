/// Surface interval of a dive: the one stored in Logbook.Surfint (DiveMate
/// writes it as "H:MM", hours can exceed 24) or, when empty (libdivecomputer
/// doesn't provide it), the gap since the end of the previous dive.
library;

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';

/// Minutes from a "H:MM" string, or null if it doesn't parse.
int? parseSurfint(String? s) {
  final m = RegExp(r'^\s*(\d+):(\d{1,2})\s*$').firstMatch(s ?? '');
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// Surface interval of [dive] in minutes (stored, else computed), or null
/// when there is no previous dive or the dates are missing.
int? surfaceIntervalMinutes(DivemateDb db, Dive dive) {
  final stored = parseSurfint(dive.surfaceInterval);
  if (stored != null) return stored;
  final prev = db.previousDive(dive.id);
  return prev == null ? null : gapMinutes(prev, dive);
}

/// Minutes from the end of [prev] to the start of [dive], or null when a date
/// is missing or they overlap.
int? gapMinutes(Dive prev, Dive dive) {
  final start = dive.date, prevStart = prev.date;
  if (start == null || prevStart == null) return null;
  final prevEnd = prevStart
      .add(Duration(seconds: ((prev.durationMin ?? 0) * 60).round()));
  final gap = start.difference(prevEnd).inMinutes;
  return gap < 0 ? null : gap;
}

/// DiveMate's Surfint text: "H:MM" (hours can exceed 24).
String formatSurfint(int minutes) =>
    '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';

/// Readable interval: "42 min", "3 h 36 min", "6 d 23 h".
String formatInterval(int minutes) {
  final d = minutes ~/ 1440, h = (minutes % 1440) ~/ 60, m = minutes % 60;
  if (d > 0) return '$d d $h h';
  if (h > 0) return '$h h ${m.toString().padLeft(2, '0')} min';
  return '$m min';
}
