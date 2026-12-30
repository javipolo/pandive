import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/apply_dive_type.dart';

void main() {
  const empty = Cylinder(size: 12); // no pressures
  const used = Cylinder(size: 15, pressureStart: 200, pressureEnd: 50);
  const typeA = Cylinder(size: 7, name: 'L');
  const typeB = Cylinder(size: 7, name: 'R');

  test('type with cylinders: drops empty ones, keeps those with pressures, adds its own', () {
    final r = applyDiveTypeTanks([empty, used], [typeA, typeB]);
    expect(r.map((c) => c.name ?? c.size.toString()),
        ['15.0', 'L', 'R']); // empty out, used first, then type
    expect(r.length, 3);
  });

  test("only an empty cylinder + type: only the type's remains", () {
    final r = applyDiveTypeTanks([empty], [typeA]);
    expect(r, [typeA]);
  });

  test('type without cylinders: changes nothing', () {
    final r = applyDiveTypeTanks([empty, used], const []);
    expect(r, [empty, used]);
  });

  test("the type's cylinders already filled in: not duplicated", () {
    const filled = Cylinder(
        size: 11.1,
        pressureStart: 200,
        pressureEnd: 60,
        material: TankMaterial.aluminium);
    const side = Cylinder(size: 11.1, material: TankMaterial.aluminium);
    final r = applyDiveTypeTanks([filled, filled], [side, side]);
    expect(r, [filled, filled]);
  });

  test('covers only the missing ones (1 filled + type with 2 → 2)', () {
    const filled = Cylinder(size: 11.1, pressureStart: 200);
    const side = Cylinder(size: 11.1, material: TankMaterial.aluminium);
    final r = applyDiveTypeTanks([filled], [side, side]);
    expect(r, [filled, side]);
  });

  test('another material or size: added', () {
    const steel =
        Cylinder(size: 11.1, pressureStart: 200, material: TankMaterial.steel);
    const alu = Cylinder(size: 11.1, material: TankMaterial.aluminium);
    expect(applyDiveTypeTanks([steel], [alu]), [steel, alu]);
    expect(applyDiveTypeTanks([used], [typeA]), [used, typeA]);
  });

  test('tankHasPressure: only with a start or end above 0', () {
    expect(tankHasPressure(empty), isFalse);
    expect(tankHasPressure(used), isTrue);
    expect(tankHasPressure(const Cylinder(pressureStart: 200)), isTrue);
    expect(tankHasPressure(const Cylinder(pressureEnd: 50)), isTrue);
  });

  group('bottom gas on added cylinders', () {
    const main = Cylinder(
        size: 12, pressureStart: 200, pressureEnd: 60, o2: 32, he: 0);

    test("uses the computer's O2 when known", () {
      final r = applyDiveTypeTanks([main], [typeA, typeB], computerO2: 28);
      expect(r.first, same(main)); // existing untouched
      expect([for (final c in r.skip(1)) c.o2], [28, 28]);
      expect(r[1].name, 'L');
    });

    test('falls back to the existing main cylinder mix', () {
      const tx = Cylinder(size: 12, pressureStart: 200, o2: 18, he: 35);
      final r = applyDiveTypeTanks([tx], [typeA]);
      expect((r[1].o2, r[1].he), (18, 35));
    });

    test('an empty cylinder still gives its mix', () {
      const emptyNx = Cylinder(size: 12, o2: 32);
      final r = applyDiveTypeTanks([emptyNx], [typeA]);
      expect(r.single.o2, 32);
    });

    test('no gas known: template as is', () {
      final r = applyDiveTypeTanks([empty], [typeA]);
      expect(r, [typeA]);
    });
  });
}
