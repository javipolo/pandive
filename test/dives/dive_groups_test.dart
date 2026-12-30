import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/dive_groups.dart';

void main() {
  Dive on(int year, int month) =>
      Dive(id: 1, date: DateTime(year, month, 3, 10));

  test('years and months in the order of the list, undated dives apart', () {
    final groups = groupByYearMonth([
      on(2024, 6),
      on(2024, 5),
      on(2024, 6), // out of order (another sort): joins its month
      on(2023, 6),
      const Dive(id: 1),
    ]);
    expect([for (final y in groups) y.key.year], [2024, 2023, null]);
    expect(groups.first.indices, [0, 1, 2]);
    expect([for (final m in groups.first.months) m.indices], [
      [0, 2],
      [1],
    ]);
    // Collapsing June 2024 doesn't collapse June 2023, nor a year its month.
    final keys = {
      for (final y in groups) ...[y.key, for (final m in y.months) m.key],
    };
    expect(keys, hasLength(7));
  });
}
