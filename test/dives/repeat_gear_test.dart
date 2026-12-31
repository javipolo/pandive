// New dives repeat the weight, suit and undersuit of an earlier one.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dive_types/widgets/dive_type_picker_field.dart';
import 'package:pandive/features/dives/screens/dive_editor_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/original_ddb.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  const cave = DiveGear(weight: 6, suit: 'Drysuit', undersuit: 'Thick');
  const reef = DiveGear(weight: 2, suit: 'Lycra');
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  int logged(DateTime when, DiveGear g, {String? type}) => newDive(db, when,
      weight: g.weight, suit: g.suit, undersuit: g.undersuit, diveType: type);

  Dive download(DateTime when) => db.getDive(db.importDownloaded(DownloadedDive(
      fingerprint: '$when', datetime: when, divetimeSec: 1800))!)!;

  group('what is repeated', () {
    test('the last dive before it, whatever came later', () {
      logged(DateTime(2024, 5, 1, 10), cave);
      logged(DateTime(2024, 5, 9, 10), reef);
      expect(db.gearToRepeat(DateTime(2024, 5, 5)), cave);
      expect(db.gearToRepeat(DateTime(2024, 5, 9, 12)), reef);
      expect(db.gearToRepeat(DateTime(2024, 4, 1)), isNull);
    });

    test('the last one of its type, or else of any', () {
      logged(DateTime(2024, 5, 1, 10), cave, type: 'Sidemount');
      logged(DateTime(2024, 5, 9, 10), reef, type: 'Reef');
      final when = DateTime(2024, 5, 10);
      expect(db.gearToRepeat(when, diveType: 'sidemount'), cave);
      expect(db.gearToRepeat(when, diveType: 'Wreck'), reef);
      expect(db.gearToRepeat(when), reef);
    });

    test('skips dives without gear (0 kg is none) and gear over a year old',
        () {
      logged(DateTime(2024, 5, 1, 10), cave);
      logged(DateTime(2024, 5, 2, 10), const DiveGear(weight: 0));
      expect(db.gearToRepeat(DateTime(2024, 5, 3)), cave);
      expect(db.gearToRepeat(DateTime(2025, 6, 1)), isNull);
    });

    test('a file of plain DiveMate is still readable', () {
      final tmp = Directory.systemTemp.createTempSync('pandive_gear');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final path = '${tmp.path}/a.ddb';
      DivemateDb.createEmpty(path)
        ..createDive(DiveDraft(when: DateTime(2024), gear: cave))
        ..close();
      stripPandive(path);
      final original = DivemateDb.open(path, readOnly: true);
      addTearDown(original.close);
      expect(original.listDives().single.suit, 'Drysuit');
    });
  });

  group('downloads', () {
    test('repeat it, newest first too, and follow the type set later', () {
      logged(DateTime(2024, 4, 1, 10), cave, type: 'Sidemount');
      logged(DateTime(2024, 5, 1, 10), reef);
      final late = download(DateTime(2024, 5, 3, 10));
      final early = download(DateTime(2024, 5, 2, 10));
      expect([late.gear, early.gear], [reef, reef]);
      expect(late.gearRepeated, isTrue);

      db.setDivesGear([early.id], early.gear, const DiveGear(weight: 3));
      db.setDivesType('Sidemount', [late.id, early.id]);
      expect(db.getDive(early.id)!.gear, const DiveGear(weight: 3));
      // The last Sidemount dive is now the one the user corrected.
      expect(db.getDive(late.id)!.gear, const DiveGear(weight: 3));
    });

    test('setting a type gives no gear to a dive that had none', () {
      final old = newDive(db, DateTime(2024, 5, 2, 10));
      logged(DateTime(2024, 5, 1, 10), cave, type: 'Sidemount');
      db.setDivesType('Sidemount', [old]);
      expect(db.getDive(old)!.gear.isEmpty, isTrue);
    });
  });

  test('turned off, nothing is repeated; what already was stays', () {
    logged(DateTime(2024, 5, 1, 10), cave, type: 'Sidemount');
    final before = download(DateTime(2024, 5, 2, 10));
    db.setRepeatsGear(false);
    expect(download(DateTime(2024, 5, 3, 10)).gear.isEmpty, isTrue);
    db.setDivesType('Sidemount', [before.id]);
    expect(db.getDive(before.id)!.gear, cave);
    db.setRepeatsGear(true);
    expect(download(DateTime(2024, 5, 4, 10)).gear, cave);
  });

  test('a batch change writes only what was changed', () {
    final a = logged(DateTime(2024, 5, 1, 10), cave);
    final b = logged(DateTime(2024, 5, 2, 10), reef);
    final before = DiveGear.common([cave, reef]);
    expect(before.isEmpty, isTrue);
    db.setDivesGear([a, b], before, const DiveGear(weight: 4));
    expect(db.getDive(a)!.gear,
        const DiveGear(weight: 4, suit: 'Drysuit', undersuit: 'Thick'));
    expect(db.getDive(b)!.gear, const DiveGear(weight: 4, suit: 'Lycra'));
  });

  group('the editor', () {
    String text(WidgetTester tester, String label) => tester
        .widget<TextField>(find.widgetWithText(TextField, label))
        .controller!
        .text;
    Future<void> type(WidgetTester tester, String name) async {
      await tapOn(tester, find.byType(DiveTypePickerField));
      await tapText(tester, name);
    }

    testWidgets('a new dive starts with it and follows the type',
        (tester) async {
      final now = DateTime.now();
      db.createDiveType('Sidemount', const []);
      logged(now.subtract(const Duration(days: 9)), cave, type: 'Sidemount');
      logged(now.subtract(const Duration(days: 2)), reef);
      await pumpAndGo(
          tester,
          (c) => Navigator.of(c).push(MaterialPageRoute<void>(
              builder: (_) => DiveEditorScreen(db: db))));
      expect(text(tester, t.fieldSuit), 'Lycra');
      await type(tester, 'Sidemount');
      expect(text(tester, t.fieldUndersuit), 'Thick');
      await tapOn(tester, find.text(t.save));
      final saved = db.listDives().first;
      expect((saved.gear, saved.gearRepeated), (cave, true));
    });

    testWidgets('what the user entered stays when the type changes',
        (tester) async {
      final now = DateTime.now();
      db.createDiveType('Sidemount', const []);
      logged(now.subtract(const Duration(days: 9)), cave, type: 'Sidemount');
      logged(now.subtract(const Duration(days: 2)), reef);
      await pumpAndGo(
          tester,
          (c) => Navigator.of(c).push(MaterialPageRoute<void>(
              builder: (_) => DiveEditorScreen(db: db))));
      // Another suit, from the ones used before.
      await tapOn(tester, find.byTooltip(t.fieldSuit));
      await tapText(tester, 'Drysuit');
      await type(tester, 'Sidemount');
      expect(text(tester, t.fieldWeightKg), '2.0');
      await tapOn(tester, find.text(t.save));
      final saved = db.listDives().first;
      expect(saved.gear, const DiveGear(weight: 2, suit: 'Drysuit'));
      expect(saved.gearRepeated, isFalse);
    });
  });
}
