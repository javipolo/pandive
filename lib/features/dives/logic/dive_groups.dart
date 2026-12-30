/// Groups a dive list by year and month for its headers.
library;

import 'package:pandive/core/models/models.dart';

/// A year or, with [month], one of its months; undated dives have neither.
typedef GroupKey = ({int? year, int? month});

/// [indices]: positions in the list of the dives it holds.
typedef MonthGroup = ({GroupKey key, List<int> indices});
typedef YearGroup = ({GroupKey key, List<int> indices, List<MonthGroup> months});

GroupKey _yearOf(Dive d) => (year: d.date?.year, month: null);

/// Undated dives still have a month group, told apart from their year's.
GroupKey _monthOf(Dive d) => (year: d.date?.year, month: d.date?.month ?? 0);

/// Years and months in the order they first appear in [dives].
List<YearGroup> groupByYearMonth(List<Dive> dives) {
  final years = <GroupKey, Map<GroupKey, List<int>>>{};
  for (final (i, d) in dives.indexed) {
    ((years[_yearOf(d)] ??= {})[_monthOf(d)] ??= []).add(i);
  }
  return [
    for (final MapEntry(key: year, value: months) in years.entries)
      (
        key: year,
        indices: [for (final m in months.values) ...m]..sort(),
        months: [
          for (final m in months.entries) (key: m.key, indices: m.value),
        ],
      ),
  ];
}
