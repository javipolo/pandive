/// Fills in dives by cross-checking with another .ddb (a buddy's): pairs them
/// by date/time, copies the dive site and adds a chosen buddy.
library;

import 'package:pandive/core/db/chunked_writes.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/wall_clock.dart';
import 'package:pandive/core/models/models.dart';

/// Copyable data of a source .ddb dive that pairs with one of ours.
class DiveMatch {
  final String? place;
  final String? country;
  final double? lat;
  final double? lon;
  const DiveMatch({this.place, this.country, this.lat, this.lon});
}

/// Pairs the dives of [target] with those of [source] on the same day, closest
/// in time and at most an hour apart (yields to the event loop so the UI stays alive).
/// Returns the target's dives with a match and the data of that match.
Future<({List<Dive> dives, Map<int, DiveMatch> matches})> matchDives(
    {required DivemateDb target,
    required DivemateDb source}) async {
  // Indexes the source by day once (avoids re-querying for each dive).
  final byDay = <DateTime, List<Dive>>{};
  for (final d in source.listDives()) {
    final dt = d.date;
    if (dt != null) (byDay[_day(dt)] ??= []).add(d);
  }
  final matches = <int, DiveMatch>{};
  final dives = <Dive>[];
  for (final (i, d) in target.listDives().indexed) {
    final dt = d.date;
    final best = dt == null ? null : _closest(byDay[_day(dt)], dt);
    if (best != null) {
      matches[d.id] = _matchFrom(source, best);
      dives.add(d);
    }
    if (i % 20 == 19) await Future<void>.delayed(Duration.zero);
  }
  return (dives: dives, matches: matches);
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

Dive? _closest(List<Dive>? candidates, DateTime when) {
  Dive? best;
  var bestDiff = const Duration(hours: 1);
  for (final c in candidates ?? const <Dive>[]) {
    final diff = clockDifference(when, c.date!).abs();
    if (best == null ? diff <= bestDiff : diff < bestDiff) {
      (best, bestDiff) = (c, diff);
    }
  }
  return best;
}

/// Builds the copyable data from a source .ddb dive.
DiveMatch _matchFrom(DivemateDb source, Dive best) {
  final site = best.placeId != null ? source.getSite(best.placeId!) : null;
  return DiveMatch(
    place: site?.name ?? best.place,
    country: site?.country ?? best.country,
    lat: site?.lat,
    lon: site?.lon,
  );
}

/// Applies the [matches] to the [selected] dives of logbook [db]: copies ONLY the
/// dive site and adds the chosen [buddy]. Doesn't touch cylinders, notes or anything
/// else of the dive. Returns the number of dives updated.
Future<int> applyDdbFill(DivemateDb db,
        {required Map<int, DiveMatch> matches,
        required Set<int> selected,
        required String buddy,
        void Function(int done, int total)? onProgress}) =>
    writeInChunks(db, selected.toList(), onProgress: onProgress, (id) {
      final m = matches[id];
      if (m == null) return false;
      if (m.place case final place? when place.trim().isNotEmpty) {
        db.setDivePlace(id, place, country: m.country, lat: m.lat, lon: m.lon);
      }
      if (buddy.trim().isNotEmpty) db.addDiveBuddies(id, [buddy]);
      return true;
    });
