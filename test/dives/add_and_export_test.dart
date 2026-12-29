// Adding a dive from the sheet, renumbering after saving one out of order, the
// export dialogs and a dive's tag and cylinder widgets.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dive_computer/screens/computer_pick_screen.dart';
import 'package:pandive/features/dives/logic/renumber_after_save.dart';
import 'package:pandive/features/dives/screens/dive_editor_screen.dart';
import 'package:pandive/features/dives/widgets/detail/cylinder_tile.dart';
import 'package:pandive/features/dives/widgets/list/add_dive_sheet.dart';
import 'package:pandive/features/dives/widgets/list/export_selection_dialog.dart';
import 'package:pandive/features/tags/widgets/tag_chips.dart';
import 'package:pandive/features/trips/widgets/export_trips_dialog.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  for (final (label, screen) in [
    (t.newDiveManual, DiveEditorScreen),
    (t.diveTransfer, ComputerPickScreen),
  ]) {
    testWidgets('"$label" opens $screen', (tester) async {
      final settings = (await tester.runAsync(testSettings))!;
      await pumpAndGo(tester, (c) => showAddDiveSheet(c, db, settings));
      await tapText(tester, label);
      expect(find.byType(screen), findsOne);
    }, variant: onLinux);
  }

  group('a dive saved before others already numbered', () {
    late int late, early;
    setUp(() {
      late = newDive(db, DateTime(2024, 5, 2, 10), number: 1);
      early = newDive(db, DateTime(2024, 5, 1, 10), number: 2);
    });
    List<int?> numbers() =>
        [db.getDive(early)!.number, db.getDive(late)!.number];

    testWidgets('asks before renumbering', (tester) async {
      db.setAutoNumber(false);
      await pumpAndGo(tester, (c) => renumberAfterSave(c, db, early));
      await tapText(tester, t.notNow);
      expect(numbers(), [2, 1]);
      await tapText(tester, 'go');
      await tapText(tester, t.renumberDives);
      expect(numbers(), [1, 2]);
    });

    testWidgets('just does it with automatic numbering', (tester) async {
      db.setAutoNumber(true);
      await pumpAndGo(tester, (c) => renumberAfterSave(c, db, early));
      expect(find.byType(AlertDialog), findsNothing);
      expect(numbers(), [1, 2]);
    });
  });

  testWidgets('exporting trips lists them and asks about the profiles',
      (tester) async {
    bool? profiles;
    db.createTrip('Malta');
    await pumpAndGo(tester,
        (c) async => profiles = await showExportTripsDialog(c, db.listTrips()));
    expect(find.text('• Malta'), findsOne);
    await tapText(tester, t.exportWithProfiles);
    await tapText(tester, t.exportAction);
    expect(profiles, true);
    await tapText(tester, 'go');
    await tapText(tester, t.cancel);
    expect(profiles, isNull);
  });

  testWidgets('exporting a selection asks for its name', (tester) async {
    ({String name, bool profiles})? choice;
    await pumpAndGo(tester,
        (c) async => choice = await showExportSelectionDialog(c));
    await tester.enterText(find.byType(TextField), ' Malta ');
    await tapText(tester, t.exportAction);
    expect(choice, (name: 'Malta', profiles: false));
  });

  testWidgets('a tag of the dive that its site also has appears once',
      (tester) async {
    const cave = Tag(id: 1, name: 'cave'), wreck = Tag(id: 2, name: 'wreck');
    await pumpScreen(
        tester,
        const Scaffold(
            body: TagChips(own: [cave], inherited: [
          InheritedTag(cave, TagSource.site),
          InheritedTag(wreck, TagSource.diveType),
        ])));
    expect(find.text('cave'), findsOne);
    expect(find.byTooltip(t.tagFromDiveType), findsOne);
    expect(find.byTooltip(t.tagFromSite), findsNothing);
  });

  testWidgets('a cylinder says its gas, size and pressures', (tester) async {
    await pumpScreen(
        tester,
        const Scaffold(
            body: CylinderTile(
                cylinder: Cylinder(
                    size: 12, pressureStart: 200, pressureEnd: 50, o2: 32))));
    expect(find.textContaining('200 → 50 bar'), findsOne);
    expect(find.textContaining('32'), findsWidgets);
  });
}
