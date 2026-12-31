// The dives of one site: searching in them and acting on them.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/dives/screens/filtered_dives_screen.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  late DivemateDb db;

  testWidgets('searches only in its dives, and lists what is left after a delete',
      (tester) async {
    db = tempLogbook();
    final site = db.findOrCreateSite('Medes');
    final other = db.findOrCreateSite('Tossa');
    newDive(db, DateTime(2024, 5, 1, 10), placeId: site, place: 'Medes',
        buddy: 'Ana');
    newDive(db, DateTime(2024, 5, 2, 10), placeId: site, place: 'Medes',
        buddy: 'Luis');
    newDive(db, DateTime(2024, 5, 3, 10), placeId: other, place: 'Tossa',
        buddy: 'Ana');
    final settings = (await tester.runAsync(testSettings))!;
    await pumpAndGo(tester,
        (c) => openSiteDives(c, db, settings, db.getSite(site)!));
    expect(find.widgetWithText(AppBar, 'Medes'), findsOne);
    expect(find.text('Tossa'), findsNothing);
    final rows = find.descendant(
        of: find.byType(ListView), matching: find.text('Medes'));
    expect(rows, findsNWidgets(2));

    await tapOn(tester, find.byIcon(Icons.search));
    await tester.enterText(find.byType(TextField), 'ana');
    await tester.pumpAndSettle();
    expect(rows, findsOne);
    await tapOn(tester, find.byIcon(Icons.arrow_back)); // leaves the search
    expect(rows, findsNWidgets(2));

    await tester.longPress(rows.first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.search), findsNothing);
    await tapOn(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, 'Delete');
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(rows, findsOne);
  }, variant: onLinux);

  testWidgets('a search that changes under the ticks acts on what is ticked',
      (tester) async {
    db = tempLogbook();
    final site = db.findOrCreateSite('Medes');
    final ana = newDive(db, DateTime(2024, 5, 1, 10),
        placeId: site, place: 'Medes', buddy: 'Ana');
    final luis = newDive(db, DateTime(2024, 5, 2, 10),
        placeId: site, place: 'Medes', buddy: 'Luis');
    final settings = (await tester.runAsync(testSettings))!;
    await pumpAndGo(tester,
        (c) => openSiteDives(c, db, settings, db.getSite(site)!));
    await tapOn(tester, find.byIcon(Icons.search));
    await tester.enterText(find.byType(TextField), 'ana');
    await tester.pumpAndSettle();
    await tester.longPress(find.descendant(
        of: find.byType(ListView), matching: find.text('Medes')));
    await tester.pumpAndSettle();
    await tapOn(tester, find.byIcon(Icons.arrow_back)); // now Luis's is first
    expect(find.text('1 selected'), findsOne);
    await tapOn(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, 'Delete');
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(db.listDives().single.id, luis);
    expect(db.listDeletedDives().single.id, ana);
  }, variant: onLinux);
}
