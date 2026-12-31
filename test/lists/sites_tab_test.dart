import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/geo/coords.dart';
import 'package:pandive/features/dives/screens/filtered_dives_screen.dart';
import 'package:pandive/features/sites/screens/site_info_screen.dart';
import 'package:pandive/features/sites/screens/sites_tab.dart';
import 'package:pandive/features/tools/screens/tools_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;

  setUp(() {
    db = tempLogbook();
    db.findOrCreateSite('Medes', country: 'Spain', lat: 42.05, lon: 3.22);
    final hole = db.findOrCreateSite('Blue Hole', country: 'Malta');
    db.findOrCreateSite('Cirkewwa', country: 'Malta');
    newDive(db, DateTime(2024), place: 'Blue Hole', placeId: hole);
  });

  Future<void> open(WidgetTester tester,
          {String query = '', bool byDives = false}) async =>
      pumpScreen(
          tester,
          SitesTab(
              db: db,
              settings: await testSettings(),
              query: query,
              collapseAll: false,
              sortByDives: byDives));

  double y(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('grouped by country, or by number of dives', (tester) async {
    await open(tester);
    expect(find.text('MALTA  (2)'), findsOneWidget);
    await tapText(tester, 'MALTA  (2)');
    expect(find.text('Cirkewwa'), findsNothing);
    await open(tester, byDives: true);
    expect(find.text('MALTA  (2)'), findsNothing);
    expect(y(tester, 'Blue Hole'), lessThan(y(tester, 'Medes')));
  });

  testWidgets('select all takes only the ones found; deleting asks first',
      (tester) async {
    await open(tester, query: 'malta');
    expect(find.text('Medes'), findsNothing);
    await tester.longPress(find.text('Cirkewwa'));
    await tester.pumpAndSettle();
    await tapOn(tester, find.byTooltip(t.selectAll));
    await tapOn(tester, find.byTooltip(t.delete));
    await tapText(tester, t.cancel);
    expect(db.listSites(), hasLength(3));
    await tapOn(tester, find.byTooltip(t.delete));
    await tapOn(tester, find.widgetWithText(FilledButton, t.delete));
    expect([for (final s in db.listSites()) s.name], ['Medes']);
    expect(db.listDives().single.place, 'Blue Hole');
  });

  testWidgets('the details of a site: next one, and delete', (tester) async {
    await open(tester, query: 'malta');
    await tapText(tester, 'Cirkewwa');
    expect(find.text(t.noLocation), findsOneWidget);
    await tapOn(tester, find.byTooltip(t.delete));
    await tapOn(tester, find.widgetWithText(FilledButton, t.delete));
    expect(db.listSites(), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap opens the site, the icon on the right its dives',
      (tester) async {
    await open(tester, query: 'blue');
    await tapText(tester, 'Blue Hole');
    expect(find.byType(SiteInfoScreen), findsOneWidget);
    await tapOn(tester, find.byTooltip('Back'));
    await tapOn(tester, find.byTooltip(t.navDives));
    expect(find.byType(FilteredDivesScreen), findsOneWidget);
  });

  testWidgets('coordinates change format, not position', (tester) async {
    await pumpScreen(
        tester, ToolsScreen(settings: await testSettings(), db: db));
    final had = db.coordStyleCounts()[CoordStyle.dms]! > 0
        ? CoordStyle.dms
        : CoordStyle.decimal;
    final wanted =
        had == CoordStyle.dms ? CoordStyle.decimal : CoordStyle.dms;
    await tapText(tester, t.coordsTool);
    await tapText(tester,
        wanted == CoordStyle.decimal ? t.coordsToDecimal : t.coordsToDms);
    expect(find.text(t.coordsResult(1)), findsOneWidget);
    expect(db.coordStyleCounts()[wanted], 1);
    final medes = db.listSites().firstWhere((s) => s.name == 'Medes');
    expect(medes.lat, closeTo(42.05, 1e-5));
    expect(medes.lon, closeTo(3.22, 1e-5));
  });
}
