// The main screen over a real logbook: tabs, side menu and search.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/features/home/screens/home_screen.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  late DivemateDb db;
  var changeDb = 0;

  Future<void> open(WidgetTester tester) async {
    db = tempLogbook();
    newDive(db, DateTime(2024, 5, 1, 10), place: 'Medes', buddy: 'Ana');
    newDive(db, DateTime(2024, 6, 1, 22), place: 'Tossa', buddy: 'Luis');
    db.backfillBuddyIds();
    changeDb = 0;
    await pumpScreen(
        tester,
        HomeScreen(
          db: db,
          settings: await testSettings(),
          onChangeDb: () => changeDb++,
          onReplaceContent: (_) async {},
          onReplaceDb: (_) async {},
        ));
  }

  Finder inAppBar(String text) =>
      find.descendant(of: find.byType(AppBar), matching: find.text(text));

  Future<void> openMenu(WidgetTester tester, String entry) async {
    await tapOn(tester, find.byTooltip('Open navigation menu'));
    await tapOn(tester,
        find.descendant(of: find.byType(Drawer), matching: find.text(entry)));
  }

  testWidgets('the bottom bar switches between dives, sites and buddies',
      (tester) async {
    await open(tester);
    expect(inAppBar('Dives'), findsOneWidget);
    expect(find.text('Medes'), findsOneWidget);
    await tapOn(tester, find.byIcon(Icons.people_outline));
    expect(inAppBar('Buddies'), findsOneWidget);
    await tapText(tester, 'Dormant (2)'); // no dives for over two years
    expect(find.text('Ana'), findsOneWidget);
    await tapOn(tester, find.byIcon(Icons.place_outlined));
    expect(inAppBar('Sites'), findsOneWidget);
  }, variant: onLinux);

  testWidgets('every section of the side menu opens', (tester) async {
    await open(tester);
    for (final tab in ['Tags', 'Equipment', 'Stats']) {
      await openMenu(tester, tab);
      expect(inAppBar(tab), findsOneWidget, reason: tab);
    }
    for (final screen in [
      'Trips', 'Tools', 'Settings', 'About', //
    ]) {
      await openMenu(tester, screen);
      expect(inAppBar(screen), findsOneWidget, reason: screen);
      await tapOn(tester, find.byTooltip('Back'));
    }
  }, variant: onLinux);

  testWidgets('search filters the dives and leaving it shows them all',
      (tester) async {
    await open(tester);
    await tapOn(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'medes');
    await tester.pumpAndSettle();
    expect(find.text('Medes'), findsOneWidget);
    expect(find.text('Tossa'), findsNothing);
    await tapOn(tester, find.byIcon(Icons.clear));
    expect(find.text('Tossa'), findsOneWidget);
  }, variant: onLinux);

  testWidgets('collapsing hides the dives under their year', (tester) async {
    await open(tester);
    await tapOn(tester, find.byIcon(Icons.unfold_less));
    expect(find.text('Medes'), findsNothing);
    await tapOn(tester, find.textContaining('2024'));
    expect(find.textContaining('MAY'), findsOneWidget); // the year opens, not its months
    expect(find.text('Medes'), findsNothing);
  }, variant: onLinux);

  testWidgets('shows data written elsewhere, and goes to a requested section',
      (tester) async {
    await open(tester);
    newDive(db, DateTime(2024, 7, 1, 10), place: 'Begur');
    bumpDataRevision();
    await tester.pumpAndSettle();
    expect(find.text('Begur'), findsOneWidget);
    homeSectionRequest.value = HomeSection.stats;
    await tester.pumpAndSettle();
    expect(inAppBar('Stats'), findsOneWidget);
    expect(homeSectionRequest.value, isNull);
  }, variant: onLinux);

  testWidgets('changing the database is confirmed first', (tester) async {
    await open(tester);
    await openMenu(tester, 'Settings');
    await tapText(tester, 'Change database');
    await tapText(tester, 'Cancel');
    expect(changeDb, 0);
    await tapText(tester, 'Change database');
    await tapOn(tester, find.widgetWithText(FilledButton, 'Change database'));
    expect(changeDb, 1);
  }, variant: onLinux);
}
