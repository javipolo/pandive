/// Tool "Fill surface intervals": for the owner's dives with no Surfint
/// (e.g. imported from SSI or downloaded with Pandive), works out the gap
/// since the end of the previous dive and writes it as DiveMate does
/// ("H:MM"). Plan first (for the review list), then apply the ticked ones.
library;

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/surface_interval.dart';

class SurfintFillEntry {
  final Dive dive;
  final int minutes;

  /// One of the two dives has no real time (see [placeholderTime]): the
  /// value is only a guess, so the review list leaves it unticked.
  final bool approx;
  const SurfintFillEntry(this.dive, this.minutes, {this.approx = false});
}

/// Times that most likely mean "no time known": 00:00 (empty Entrytime) or
/// 12:00–12:09, where the SSI import puts dives whose CSV has no time
/// (12:00, +1 min for each one already there).
bool placeholderTime(DateTime? t) =>
    t != null &&
    t.second == 0 &&
    ((t.hour == 0 && t.minute == 0) || (t.hour == 12 && t.minute < 10));

/// Dives without a surface interval for which one can be computed (there is
/// a previous dive, both have dates and they don't overlap), most recent
/// first like the dives list.
List<SurfintFillEntry> planSurfintFill(DivemateDb db) {
  final dives = db.listDives().reversed.toList(); // oldest first
  final out = <SurfintFillEntry>[];
  for (var i = 1; i < dives.length; i++) {
    final d = dives[i];
    if (parseSurfint(d.surfaceInterval) != null) continue;
    final prev = dives[i - 1];
    final gap = gapMinutes(prev, d);
    if (gap == null) continue;
    out.add(SurfintFillEntry(d, gap,
        approx: placeholderTime(prev.date) || placeholderTime(d.date)));
  }
  return out.reversed.toList();
}

/// Writes the entries' Surfint in chunks (one transaction each, yielding in
/// between so the UI stays responsive). Returns how many were written.
Future<int> applySurfintFill(DivemateDb db, List<SurfintFillEntry> entries,
    {void Function(int done, int total)? onProgress}) async {
  const chunk = 100;
  for (var i = 0; i < entries.length; i += chunk) {
    final part = entries.skip(i).take(chunk);
    db.inTransaction(() {
      for (final e in part) {
        db.updateDive(e.dive.id, {'Surfint': formatSurfint(e.minutes)});
      }
    });
    onProgress?.call(i + part.length, entries.length);
    await Future<void>.delayed(Duration.zero);
  }
  return entries.length;
}
