import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/apply_dive_type.dart';

void main() {
  const empty = Cylinder(size: 12); // no pressures
  const used = Cylinder(size: 15, pressureStart: 200, pressureEnd: 50);
  const typeA = Cylinder(size: 7, name: 'L');
  const typeB = Cylinder(size: 7, name: 'R');

  test('tipo con botellas: descarta vacías, conserva con presiones, añade tipo', () {
    final r = applyDiveTypeTanks([empty, used], [typeA, typeB]);
    expect(r.map((c) => c.name ?? c.size.toString()),
        ['15.0', 'L', 'R']); // empty out, used first, then type
    expect(r.length, 3);
  });

  test('solo botella vacía + tipo: queda solo el tipo', () {
    final r = applyDiveTypeTanks([empty], [typeA]);
    expect(r, [typeA]);
  });

  test('tipo sin botellas: no toca nada', () {
    final r = applyDiveTypeTanks([empty, used], const []);
    expect(r, [empty, used]);
  });

  test('botellas ya rellenas del tipo: no se duplican', () {
    const filled = Cylinder(
        size: 11.1,
        pressureStart: 200,
        pressureEnd: 60,
        material: TankMaterial.aluminium);
    const side = Cylinder(size: 11.1, material: TankMaterial.aluminium);
    final r = applyDiveTypeTanks([filled, filled], [side, side]);
    expect(r, [filled, filled]);
  });

  test('solo cubre las que faltan (1 rellena + tipo de 2 → 2)', () {
    const filled = Cylinder(size: 11.1, pressureStart: 200);
    const side = Cylinder(size: 11.1, material: TankMaterial.aluminium);
    final r = applyDiveTypeTanks([filled], [side, side]);
    expect(r, [filled, side]);
  });

  test('distinto material o tamaño: se añade', () {
    const steel =
        Cylinder(size: 11.1, pressureStart: 200, material: TankMaterial.steel);
    const alu = Cylinder(size: 11.1, material: TankMaterial.aluminium);
    expect(applyDiveTypeTanks([steel], [alu]), [steel, alu]);
    expect(applyDiveTypeTanks([used], [typeA]), [used, typeA]);
  });

  test('tankHasPressure: solo con entrada o salida > 0', () {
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
