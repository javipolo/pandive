/// What tends to stay the same from one dive to the next: weight, suit and
/// undersuit. New dives repeat it (see db_gear.dart).
library;

class DiveGear {
  final double? weight; // kg
  final String? suit;
  final String? undersuit;

  const DiveGear({this.weight, this.suit, this.undersuit});

  /// DiveMate stores 0 kg when no weight was entered.
  bool get isEmpty =>
      (weight ?? 0) <= 0 && suit == null && undersuit == null;

  /// What all of [gears] have in common; null where they differ.
  static DiveGear common(Iterable<DiveGear> gears) {
    T? same<T>(T? Function(DiveGear g) of) {
      final values = {for (final g in gears) of(g)};
      return values.length == 1 ? values.single : null;
    }

    return DiveGear(
        weight: same((g) => g.weight),
        suit: same((g) => g.suit),
        undersuit: same((g) => g.undersuit));
  }

  @override
  bool operator ==(Object other) =>
      other is DiveGear &&
      other.weight == weight &&
      other.suit == suit &&
      other.undersuit == undersuit;

  @override
  int get hashCode => Object.hash(weight, suit, undersuit);
}
