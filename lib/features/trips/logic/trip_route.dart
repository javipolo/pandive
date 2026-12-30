/// The route of a trip on the map.
library;

import 'package:pandive/core/models/models.dart';

/// The [sites] with coordinates where [dives] were made, in the order they were
/// first visited (those of undated dives, last).
List<DiveSite> tripRoute(List<Dive> dives, List<DiveSite> sites) {
  final firstVisit = <int, DateTime?>{};
  for (final d in dives) {
    final id = d.placeId;
    if (id == null) continue;
    final before = firstVisit[id], date = d.date;
    firstVisit[id] =
        before == null || (date != null && date.isBefore(before)) ? date : before;
  }
  final visited =
      sites.where((s) => firstVisit.containsKey(s.id) && s.hasCoords).toList();
  return visited
    ..sort((a, b) => switch ((firstVisit[a.id], firstVisit[b.id])) {
          (final x?, final y?) => x.compareTo(y),
          (null, null) => 0,
          (null, _) => 1,
          (_, null) => -1,
        });
}
