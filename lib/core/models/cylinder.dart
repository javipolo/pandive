/// Cylinder/mix of a dive (Tank table).
library;

enum TankMaterial { aluminium, steel }

class Cylinder {
  final double? size; // litres
  final double? pressureStart; // bar
  final double? pressureEnd; // bar
  final double? o2; // % oxygen
  final double? he; // % helium
  final String? name;
  final TankMaterial? material;

  const Cylinder({
    this.size,
    this.pressureStart,
    this.pressureEnd,
    this.o2,
    this.he,
    this.name,
    this.material,
  });

  /// Mix name: Nitrox EANxx / Trimix, or [air] (the translated word).
  String gasLabel(String air) {
    final o = o2;
    final h = he;
    if (o == null || o <= 0) return air;
    if (h != null && h > 0) return 'Trimix ${o.round()}/${h.round()}';
    if (o.round() == 21) return air;
    return 'Nitrox EAN${o.round()}';
  }
}
