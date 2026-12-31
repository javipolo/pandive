// Managing tank types and the dive types that use them.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dive_types/screens/dive_types_screen.dart';
import 'package:pandive/features/dive_types/widgets/dive_type_picker_field.dart';
import 'package:pandive/features/dives/screens/dive_editor_screen.dart';
import 'package:pandive/features/tank_presets/screens/tank_presets_screen.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  testWidgets('a tank type needs a name and a size', (tester) async {
    for (final p in db.listTankPresets()) {
      db.deleteTankPreset(p.id);
    }
    await pumpScreen(tester, TankPresetsScreen(db: db));
    await tapOn(tester, find.byIcon(Icons.add));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'S80');
    await tapText(tester, 'Save'); // off: no litres yet
    expect(db.listTankPresets(), isEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'Liters'), '11,1');
    await tester.pump();
    await tapText(tester, 'Save');
    final made = db.listTankPresets().single;
    expect((made.name, made.litres, made.material),
        ('S80', 11.1, TankMaterial.aluminium));

    await tapText(tester, 'S80');
    await tapText(tester, 'Steel');
    await tapText(tester, 'Save');
    expect(db.listTankPresets().single.material, TankMaterial.steel);
    await tapOn(tester, find.byIcon(Icons.delete_outline));
    await tapText(tester, 'Delete');
    expect(find.text('No tank types yet'), findsOneWidget);
  });

  testWidgets('a dive type needs a name; editing keeps its tanks',
      (tester) async {
    await pumpScreen(tester, DiveTypesScreen(db: db));
    await tapOn(tester, find.byIcon(Icons.add));
    await tapText(tester, 'Save');
    expect(find.text('A name is required'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Cave');
    await tapText(tester, 'Save');
    expect(db.listDiveTypes().single.name, 'Cave');

    db.updateDiveType(db.listDiveTypes().single.id, 'Cave',
        const [Cylinder(size: 12), Cylinder(size: 7)],
        tagIds: [db.findOrCreateTag('dark')], notes: null);
    await pumpScreen(tester, const SizedBox());
    await pumpScreen(tester, DiveTypesScreen(db: db));
    expect(find.textContaining('12.0 L + 7.0 L'), findsOneWidget);
    await tapText(tester, 'Cave');
    await tapOn(tester, find.byIcon(Icons.delete_outline)); // the 7 L one
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Cavern');
    await tapText(tester, 'Save');
    final type = db.listDiveTypes().single;
    expect(type.name, 'Cavern');
    expect([for (final c in type.tanks) c.size], [12]);
    expect(type.tags, hasLength(1));
  });

  testWidgets('notes of a type: kept with it, shown when a dive takes the type',
      (tester) async {
    db.createDiveType('Cave', const []);
    await pumpScreen(tester, DiveTypesScreen(db: db));
    await tapText(tester, 'Cave');
    await tester.enterText(
        find.widgetWithText(TextField, 'Notes'), 'Drysuit: 6 kg\nBungees high');
    await tapText(tester, 'Save');
    expect(find.text('Drysuit: 6 kg\nBungees high'), findsOneWidget);

    // Editing something else keeps them; a dive finds them by the type's name.
    await tapText(tester, 'Cave');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Cavern');
    await tapText(tester, 'Save');
    expect(db.diveTypeNotes('cavern'), 'Drysuit: 6 kg\nBungees high');
    expect(db.diveTypeNotes('Wreck'), isNull);

    await pumpScreen(tester, const SizedBox());
    await pumpScreen(tester, DiveEditorScreen(db: db));
    expect(find.textContaining('Bungees high'), findsNothing);
    await tapOn(tester, find.byType(DiveTypePickerField));
    await tapText(tester, 'Cavern');
    expect(find.textContaining('Bungees high'), findsOneWidget);
  });

  test('a logbook of an older version, without notes, opens and gains them', () {
    final tmp = Directory.systemTemp.createTempSync('pandive_type_notes');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final path = '${tmp.path}/a.ddb';
    DivemateDb.createEmpty(path).close();
    DivemateDb.open(path)
      ..createDiveType('Cave', const [])
      ..close();
    sqlite3.open(path)
      ..execute('ALTER TABLE PandiveDiveType DROP COLUMN Notes')
      ..close();
    final old = DivemateDb.open(path, readOnly: true);
    expect(old.listDiveTypes().single.notes, isNull);
    old.close();
    final own = DivemateDb.open(path);
    final id = own.listDiveTypes().single.id;
    own.updateDiveType(id, 'Cave', const [], tagIds: const [], notes: 'x');
    expect(own.listDiveTypes().single.notes, 'x');
    own.close();
  });
}
