// Choosing a port or a site, the sites map and the review of imported sites.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/sites/logic/site_import.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/buddies/screens/buddy_picker_screen.dart';
import 'package:pandive/features/ports/screens/port_picker_screen.dart';
import 'package:pandive/features/sites/screens/import_sites_screen.dart';
import 'package:pandive/features/sites/screens/site_picker_screen.dart';
import 'package:pandive/features/sites/screens/sites_map_screen.dart';
import 'package:pandive/features/tags/screens/tag_picker_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  /// Opens [screen] on top of a first one; what it returns goes to [result].
  Object? result;
  Future<void> open(WidgetTester tester, Widget screen) async {
    result = null;
    await pumpAndGo(
        tester,
        (context) async => result = await Navigator.of(context)
            .push<Object?>(MaterialPageRoute(builder: (_) => screen)));
  }

  testWidgets('picks a port', (tester) async {
    db.createPort('Estartit', lat: 42, lon: 3.2);
    final palamos = db.createPort('Palamós');
    await open(tester, PortPickerScreen(db: db));
    expect(find.textContaining(t.portNoLocation), findsOne);
    await tapText(tester, 'Palamós');
    expect((result as Port).id, palamos);
  }, variant: onLinux);

  testWidgets('a new port is picked straight away', (tester) async {
    await open(tester, PortPickerScreen(db: db));
    expect(find.text(t.noPorts), findsOne);
    await tapText(tester, t.newPort);
    await tester.enterText(find.byType(TextField).first, 'Roses');
    await tapText(tester, t.save);
    expect((result as Port).name, 'Roses');
  }, variant: onLinux);

  testWidgets('deletes a port once confirmed', (tester) async {
    db.createPort('Roses');
    await open(tester, PortPickerScreen(db: db));
    await tapOn(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, t.delete);
    expect(find.text(t.deletePortConfirm('Roses', 0)), findsOne);
    await tapText(tester, t.delete);
    expect(db.listPorts(), isEmpty);
    expect(find.text(t.noPorts), findsOne);
  }, variant: onLinux);

  testWidgets('picks a site', (tester) async {
    final id = db.createSite(const SiteDraft(name: 'Medes'));
    await open(tester, SitePickerScreen(db: db));
    await tapText(tester, 'Medes');
    expect((result as DiveSite).id, id);
  }, variant: onLinux);

  testWidgets('without coordinates the map says there is nothing to show',
      (tester) async {
    db.createSite(const SiteDraft(name: 'Medes'));
    await open(tester, SitesMapScreen(db: db));
    expect(find.text(t.noLocatedSites), findsOne);
  }, variant: onLinux);

  testWidgets('imports only the ticked sites', (tester) async {
    db.createSite(const SiteDraft(name: 'Medes'));
    final rows = planSiteImport(db, '''
      [{"name": "Medes", "country": "Spain"},
       {"name": "Ullastres", "country": "Spain"},
       {"name": "Boreas", "country": "Spain"}]''').sites;
    await open(tester, ImportSitesScreen(db: db, entries: rows));
    await tapText(tester, 'Boreas');
    await tapOn(tester, find.byType(FilledButton));
    expect(find.text(t.importSitesConfirm(1, 1)), findsOne);
    await tapText(tester, t.importSites);
    expect({for (final s in db.listSites()) s.name: s.country},
        {'Medes': 'Spain', 'Ullastres': 'Spain'});
    expect(result, 2);
  }, variant: onLinux);

  testWidgets('picks buddies, finding them without accents and adding a new one',
      (tester) async {
    final ana = db.findOrCreateBuddy('Ana');
    db.findOrCreateBuddy('Íñigo');
    await open(tester, BuddyPickerScreen(db: db, selectedIds: [ana]));
    await tester.enterText(find.byType(TextField), 'inigo');
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsNothing);
    await tapText(tester, 'Íñigo');
    await tapText(tester, t.create);
    await tester.enterText(find.byType(TextField).last, 'Marta');
    await tapText(tester, t.create);
    await tapText(tester, t.confirm);
    expect({for (final b in result! as List<Buddy>) b.name},
        {'Ana', 'Íñigo', 'Marta'});
  }, variant: onLinux);

  testWidgets('picks tags, adding a new one', (tester) async {
    final cave = db.findOrCreateTag('cave');
    db.findOrCreateTag('wreck');
    await open(tester, TagPickerScreen(db: db, selectedIds: [cave]));
    await tapText(tester, 'cave'); // unticked
    await tapText(tester, 'wreck');
    await tapOn(tester, find.byIcon(Icons.add));
    await tester.enterText(find.byType(TextField), 'night');
    await tapText(tester, t.create);
    await tapText(tester, t.confirm);
    expect({for (final x in result! as List<Tag>) x.name}, {'wreck', 'night'});
  }, variant: onLinux);
}
