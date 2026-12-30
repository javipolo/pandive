/// Surface interval basics, shared by the data layer (filled in on import)
/// and the UI: DiveMate's Logbook.Surfint text is "H:MM" (hours can exceed
/// 24); when missing it is the gap since the end of the previous dive.
library;

import 'package:pandive/core/wall_clock.dart';
import 'package:pandive/core/models/models.dart';

/// Minutes from a "H:MM" string, or null if it doesn't parse.
int? parseSurfint(String? s) {
  final m = RegExp(r'^\s*(\d+):(\d{1,2})\s*$').firstMatch(s ?? '');
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// Minutes from the end of [prev] to the start of [dive], or null when a date
/// is missing or they overlap.
int? gapMinutes(Dive prev, Dive dive) {
  final start = dive.date, prevStart = prev.date;
  if (start == null || prevStart == null) return null;
  final gap = (clockDifference(prevStart, start) -
          Duration(seconds: ((prev.durationMin ?? 0) * 60).round()))
      .inMinutes;
  return gap < 0 ? null : gap;
}

/// DiveMate's Surfint text: "H:MM" (hours can exceed 24).
String formatSurfint(int minutes) =>
    '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';

