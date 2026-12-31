import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/buddies/screens/buddies_tab.dart';
import 'package:pandive/features/buddies/widgets/buddy_sort_menu.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  Future<void> open(WidgetTester tester, {String query = ''}) async =>
      pumpScreen(
          tester,
          BuddiesTab(
              key: ValueKey(query),
              db: db,
              settings: await testSettings(),
              query: query));

  testWidgets('those not seen for two years are folded away, but searchable',
      (tester) async {
    newDive(db, DateTime.now().subtract(const Duration(days: 30)),
        buddy: 'Ana');
    newDive(db, DateTime(2015), buddy: 'Bruno');
    db.backfillBuddyIds();
    await open(tester);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Bruno'), findsNothing);
    await tapText(tester, 'Dormant (1)');
    expect(find.text('Bruno'), findsOneWidget);
    await open(tester, query: 'bru');
    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Ana'), findsNothing);
  });

  testWidgets('a dive deleted from the list of a buddy no longer counts',
      (tester) async {
    final id = newDive(db, DateTime.now().subtract(const Duration(days: 30)),
        buddy: 'Ana');
    db.backfillBuddyIds();
    await open(tester);
    expect(find.text(AppLocalizationsEn().diveCountLabel(1)), findsOneWidget);
    await tapText(tester, 'Ana');
    db.deleteDives([id]);
    await tapOn(tester, find.byType(BackButton));
    expect(find.text(AppLocalizationsEn().diveCountLabel(0)), findsOneWidget);
  });

  testWidgets('can be sorted by number of dives', (tester) async {
    final when = DateTime.now().subtract(const Duration(days: 30));
    newDive(db, when, buddy: 'Ana');
    for (var i = 1; i < 3; i++) {
      newDive(db, when.add(Duration(days: i)), buddy: 'Zoe');
    }
    db.backfillBuddyIds();
    await open(tester);
    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(y('Ana'), lessThan(y('Zoe')));
    await tapOn(tester, find.byType(BuddySortMenu));
    await tapText(tester, AppLocalizationsEn().sortByDives);
    expect(y('Zoe'), lessThan(y('Ana')));
  });

  testWidgets('add and rename', (tester) async {
    await open(tester);
    await tapText(tester, 'Add buddy');
    await tester.enterText(find.byType(TextField), 'Ana');
    await tapText(tester, 'Save');
    await tapOn(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, 'Rename');
    await tester.enterText(find.byType(TextField), 'Anna');
    await tapText(tester, 'Save');
    expect(db.listBuddies().single.name, 'Anna');
  });

  testWidgets('merging keeps the chosen one with everybody\'s dives',
      (tester) async {
    final when = DateTime.now().subtract(const Duration(days: 30));
    newDive(db, when, buddy: 'Ana');
    newDive(db, when.add(const Duration(days: 1)), buddy: 'Anna P.');
    db.backfillBuddyIds();
    await open(tester);
    await tester.longPress(find.text('Ana'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Anna P.');
    await tapOn(tester, find.byTooltip('Merge'));
    await tapText(tester, 'Anna P.');
    await tapText(tester, 'Merge');
    final left = db.listBuddies().single;
    expect((left.name, left.diveCount), ('Anna P.', 2));
    expect(find.text('Buddies merged into Anna P.'), findsOneWidget);
  });

  testWidgets('says so when the logbook cannot be written', (tester) async {
    await open(tester);
    await tapText(tester, 'Add buddy');
    await tester.enterText(find.byType(TextField), 'Ana');
    db.close();
    await tapText(tester, 'Save');
    expect(find.textContaining('Save error'), findsOne);
    expect(tester.takeException(), isNull);
  });
}
