// Editing a cylinder: what is typed, a preset, and a dive type's template.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/widgets/editor/tank_edit_sheet.dart';
import 'package:pandive/features/dives/widgets/editor/tanks_editor.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';

void main() {
  final t = AppLocalizationsEn();
  const presets = [
    TankPreset(id: 1, name: 'S80', litres: 11.1, material: TankMaterial.aluminium),
    TankPreset(id: 2, name: 'Twin', litres: 24, material: TankMaterial.steel),
  ];
  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('adds a cylinder with its gas and pressures', (tester) async {
    List<Cylinder>? tanks;
    await pumpScreen(
        tester,
        Scaffold(
            body: TanksEditor(
                tanks: const [],
                presets: presets,
                onChanged: (v) => tanks = v)));
    await tapText(tester, t.addTank);
    await tester.enterText(field(t.liters), '12,2'); // decimal comma
    await tester.enterText(field(t.pressureIn), '200');
    await tester.enterText(field(t.pressureOut), '50');
    await tester.enterText(field(t.o2pct), '32');
    await tapText(tester, t.steel);
    await tapText(tester, t.save);
    final c = tanks!.single;
    expect([c.size, c.pressureStart, c.pressureEnd, c.o2, c.he, c.material],
        [12.2, 200, 50, 32, null, TankMaterial.steel]);
  });

  testWidgets('editing one leaves the others alone', (tester) async {
    List<Cylinder>? tanks;
    await pumpScreen(
        tester,
        Scaffold(
            body: TanksEditor(
                tanks: const [
              Cylinder(name: 'Left', size: 12, pressureStart: 200),
              Cylinder(name: 'Right', size: 12, pressureStart: 210),
            ],
                presets: const [],
                onChanged: (v) => tanks = v)));
    await tapText(tester, 'Right');
    await tester.enterText(field(t.pressureOut), '60');
    await tapText(tester, t.save);
    expect([for (final c in tanks!) (c.name, c.pressureStart, c.pressureEnd)],
        [('Left', 200, null), ('Right', 210, 60)]);
    await tapOn(tester, find.byIcon(Icons.delete_outline));
    expect(tanks!.single.name, 'Left');
  });

  testWidgets('a preset fills size and material; a template has no pressures',
      (tester) async {
    Cylinder? c;
    await pumpAndGo(
        tester,
        (context) async => c =
            await showTankEditSheet(context, presets: presets, template: true));
    expect(field(t.pressureIn), findsNothing);
    await tapOn(tester, find.byType(DropdownButtonFormField<TankPreset>));
    await tapOn(tester, find.textContaining('Twin'));
    await tapText(tester, t.save);
    expect((c!.name, c!.size, c!.material), ('Twin', 24, TankMaterial.steel));
  });
}
