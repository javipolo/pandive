// A site's page and the maps. The map images don't load in tests: what counts
// is what is drawn on them.
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/site_map.dart';
import 'package:pandive/features/sites/screens/map_picker_screen.dart';
import 'package:pandive/features/sites/screens/site_info_screen.dart';
import 'package:pandive/features/sites/screens/sites_map_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  setUp(() {
    db = tempLogbook();
    db.createSite(const SiteDraft(name: 'Boreas', country: 'Spain'));
    db.createSite(const SiteDraft(name: 'Medes', lat: 42.05, lon: 3.22));
    db.createSite(const SiteDraft(name: 'Ullastres', lat: 41.89, lon: 3.21));
  });

  testWidgets('deleting a site shows the next one, and the last one leaves',
      (tester) async {
    final sites = db.listSites().where((s) => !s.hasCoords).toList();
    db.createSite(const SiteDraft(name: 'Tascons'));
    final all = [...sites, db.listSites().firstWhere((s) => s.name == 'Tascons')];
    await pumpAndGo(
        tester,
        (c) => Navigator.of(c).push(MaterialPageRoute<void>(
            builder: (_) =>
                SiteInfoScreen(db: db, sites: all, initialIndex: 0))));
    expect(find.text('Spain'), findsOne);
    await tapOn(tester, find.byIcon(Icons.delete_outline));
    await tapText(tester, t.delete);
    expect(find.text('Tascons'), findsWidgets);
    await tapOn(tester, find.byIcon(Icons.delete_outline));
    await tapText(tester, t.delete);
    expect(find.byType(SiteInfoScreen), findsNothing);
    expect({for (final s in db.listSites()) s.name}, {'Medes', 'Ullastres'});
  });

  testWidgets('a marker tells its site and opens its dives', (tester) async {
    DiveSite? opened;
    await pumpScreen(tester,
        SitesMapScreen(db: db, onOpenDives: (s) => opened = s));
    expect(find.byIcon(Icons.location_on), findsNWidgets(2));
    await tapOn(tester, find.byIcon(Icons.location_on));
    await tapOn(tester, find.byIcon(Icons.scuba_diving));
    expect(opened!.hasCoords, true);
  });

  testWidgets("a trip's route is numbered from port to port, with its length",
      (tester) async {
    final port = db.getPort(db.createPort('Estartit', lat: 42.05, lon: 3.2));
    await pumpScreen(
        tester,
        SitesMapScreen(
            db: db,
            sites: db.listSites(),
            connect: true,
            departure: port,
            arrival: port));
    expect(find.text('1'), findsOne);
    expect(find.text('2'), findsOne);
    expect(find.byIcon(Icons.directions_boat), findsOne);
    // Estartit - Medes - Ullastres - Estartit: 1.7 + 17.8 + 17.8 km
    final km = RegExp(r'\d+\.\d').stringMatch(tester
        .widget<Text>(find.textContaining('km'))
        .data!)!;
    expect(double.parse(km), closeTo(37.3, 0.5));
  });

  testWidgets('the picked place is the centre of the map', (tester) async {
    LatLng? picked;
    await pumpAndGo(tester, (c) async {
      picked = await pickLocation(c, const LatLng(42, 3));
    });
    await tester.drag(find.byType(SiteMap), const Offset(0, 100));
    await tester.pumpAndSettle();
    await tapText(tester, t.save);
    expect(picked!.longitude, closeTo(3, 0.001));
    expect(picked!.latitude, greaterThan(42));
  });
}
