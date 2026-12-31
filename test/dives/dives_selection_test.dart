// Actions over the dives ticked in the list.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/screens/dives_tab.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';
import '../support/wait_for.dart';

void main() {
  late DivemateDb db;
  late int medes, tossa, begur;

  Future<void> open(WidgetTester tester) async {
    db = tempLogbook();
    medes = newDive(db, DateTime(2024, 5, 1, 10),
        number: 1, durationMin: 40, place: 'Medes');
    tossa = newDive(db, DateTime(2024, 5, 1, 10, 45),
        number: 2, durationMin: 30, place: 'Tossa');
    begur = newDive(db, DateTime(2024, 5, 9, 10),
        number: 3, durationMin: 50, place: 'Begur');
    await pumpScreen(tester, DivesTab(db: db, settings: await testSettings()));
  }

  Future<void> tick(WidgetTester tester, List<String> places) async {
    await tester.longPress(find.text(places.first));
    await tester.pumpAndSettle();
    for (final p in places.skip(1)) {
      await tapText(tester, p);
    }
    expect(find.text('${places.length} selected'), findsOneWidget);
  }

  Future<void> more(WidgetTester tester, String action) async {
    await tapOn(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, action);
  }

  List<int> ids() => [for (final d in db.listDives()) d.id];

  testWidgets('delete asks first and closes the gap in the numbers',
      (tester) async {
    await open(tester);
    await tick(tester, ['Medes']);
    await more(tester, 'Delete');
    await tapText(tester, 'Cancel');
    expect(ids(), hasLength(3));
    await more(tester, 'Delete');
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(ids(), [begur, tossa]);
    expect(db.listDeletedDives().single.id, medes);
    expect([for (final d in db.listDives()) d.number], [2, 1]);
    expect(find.text('Medes'), findsNothing);
    expect(find.textContaining('selected'), findsNothing);
  });

  testWidgets('merge joins close dives and refuses distant ones',
      (tester) async {
    await open(tester);
    await tick(tester, ['Medes', 'Begur']);
    await more(tester, 'Merge');
    await tapOn(tester, find.widgetWithText(FilledButton, 'Merge'));
    expect(find.textContaining('Too much surface time'), findsOneWidget);
    expect(ids(), hasLength(3));
    // Still ticked: swap the distant one for the close one.
    await tapText(tester, 'Begur');
    await tapText(tester, 'Tossa');
    await more(tester, 'Merge');
    await tapOn(tester, find.widgetWithText(FilledButton, 'Merge'));
    expect(ids(), hasLength(2));
  });

  testWidgets('a single dive has nothing to merge with', (tester) async {
    await open(tester);
    await tick(tester, ['Medes']);
    await more(tester, 'Merge');
    expect(find.byType(AlertDialog), findsNothing);
    expect(ids(), hasLength(3));
  });

  testWidgets('a new tag goes to the ticked dives, and can be taken off',
      (tester) async {
    await open(tester);
    List<String> tags(int id) => [for (final t in db.diveTags(id)) t.name];
    await tick(tester, ['Medes', 'Tossa']);
    await more(tester, 'Add tag');
    await tapText(tester, 'New tag');
    await tester.enterText(find.byType(TextField), 'wreck');
    await tapText(tester, 'Save');
    expect(find.text('"wreck" added to 2 dives'), findsOneWidget);
    expect([tags(medes), tags(tossa), tags(begur)], [['wreck'], ['wreck'], []]);

    await tick(tester, ['Medes']);
    await more(tester, 'Remove tag');
    await tapText(tester, 'wreck');
    expect([tags(medes), tags(tossa)], [[], ['wreck']]);
  });

  testWidgets('a dive type brings its cylinders after a warning',
      (tester) async {
    await open(tester);
    db.createDiveType('Sidemount',
        const [Cylinder(size: 11.1), Cylinder(size: 11.1)]);
    await tick(tester, ['Medes', 'Begur']);
    await more(tester, 'Set dive type');
    await tapText(tester, 'Sidemount');
    await tapText(tester, 'Apply');
    expect(db.getDive(medes)!.diveType, 'Sidemount');
    expect(db.getDive(tossa)!.diveType, isNull);
    expect([for (final t in db.diveTanks(begur)) t.size], [11.1, 11.1]);
  });

  testWidgets('weight and suit go to the ticked dives', (tester) async {
    await open(tester);
    await tick(tester, ['Medes', 'Tossa']);
    await more(tester, 'Weight and suit');
    await tester.enterText(find.widgetWithText(TextField, 'Weight (kg)'), 'x');
    await tester.pump();
    await tapText(tester, 'Save'); // off: not a number
    await tester.enterText(
        find.widgetWithText(TextField, 'Weight (kg)'), '5,5');
    await tester.enterText(find.widgetWithText(TextField, 'Suit'), 'Drysuit');
    await tester.pump();
    await tapText(tester, 'Save');
    expect(find.text('Weight and suit saved in 2 dives'), findsOneWidget);
    expect(db.getDive(medes)!.gear,
        const DiveGear(weight: 5.5, suit: 'Drysuit'));
    expect(db.getDive(begur)!.gear.isEmpty, isTrue);
  });

  testWidgets('dives go to a trip created on the spot', (tester) async {
    await open(tester);
    await tick(tester, ['Medes', 'Tossa']);
    await more(tester, 'Assign to trip');
    await tapText(tester, 'New trip');
    await tester.enterText(find.byType(TextField), 'Costa Brava');
    await tapText(tester, 'Save');
    expect(db.tripNameForDive(medes), 'Costa Brava');
    expect(db.tripNameForDive(tossa), 'Costa Brava');
    expect(db.tripNameForDive(begur), isNull);
  });

  testWidgets('select all, then the statistics of the selection',
      (tester) async {
    await open(tester);
    await tick(tester, ['Medes']);
    await tapOn(tester, find.byTooltip('Select all'));
    expect(find.text('3 selected'), findsOneWidget);
    await tapOn(tester, find.byTooltip('Stats'));
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Back'), findsOneWidget);
  });

  testWidgets('export: a logbook with only the ticked dives', (tester) async {
    final dir = Directory.systemTemp.createTempSync('pandive_export');
    addTearDown(() => dir.deleteSync(recursive: true));
    useAppDir(dir);
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    String? sent;
    final m = tester.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(share, (c) async {
      sent = ((c.arguments as Map)['paths'] as List).single as String;
      return 'ok';
    });
    addTearDown(() => m.setMockMethodCallHandler(share, null));
    await open(tester);
    await tick(tester, ['Medes', 'Begur']);
    await more(tester, 'Export selection (.ddb)');
    await tester.enterText(find.byType(TextField), 'For: Ana');
    await tester.tap(find.widgetWithText(FilledButton, 'Export'));
    await waitUntil(tester, () => sent != null);
    expect(sent, endsWith(' - PanDive.ddb'));
    final out = DivemateDb.open(sent!);
    addTearDown(out.close);
    expect([for (final d in out.listDives()) d.place], ['Begur', 'Medes']);
  });
}
