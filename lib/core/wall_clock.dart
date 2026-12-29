/// Arithmetic on dates as read on a clock and a calendar. Dives and expiries
/// have no time zone: with plain DateTime sums, a change to or from summer time
/// in between would add or take away an hour.
library;

DateTime _noZone(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second);

/// What the clock moves from [from] to [to].
Duration clockDifference(DateTime from, DateTime to) =>
    _noZone(to).difference(_noZone(from));

/// [d] with its clock moved by [delta].
DateTime moveClock(DateTime d, Duration delta) {
  final m = _noZone(d).add(delta);
  return DateTime(m.year, m.month, m.day, m.hour, m.minute, m.second);
}

/// Calendar days from [from] to [to], whatever their times.
int calendarDays(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;
