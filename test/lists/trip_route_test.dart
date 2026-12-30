import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/trips/logic/trip_route.dart';

void main() {
  Dive dive(int day, int? site) => Dive(
      id: day,
      date: day == 0 ? null : DateTime(2024, 5, day, 10),
      placeId: site);
  DiveSite site(int id, {double? lat = 42}) =>
      DiveSite(id: id, name: '$id', lat: lat, lon: 3);

  test('sites in the order of their first visit, undated last', () {
    final route = tripRoute(
      [dive(9, 1), dive(3, 2), dive(2, 1), dive(0, 3), dive(4, 4), dive(1, null)],
      [site(1), site(2), site(3), site(4, lat: null), site(5)],
    );
    // 4 has no coordinates and nobody dived at 5.
    expect([for (final s in route) s.id], [1, 2, 3]);
  });
}
