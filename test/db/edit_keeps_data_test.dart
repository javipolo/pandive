// Saving a site or a dive must not lose data the user didn't touch (or typed
// in a format the screen didn't expect).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/screens/dive_detail_screen.dart';
import 'package:pandive/features/dives/screens/dive_editor_screen.dart';
import 'package:pandive/features/dive_types/widgets/dive_type_picker_field.dart';
import 'package:pandive/features/ports/screens/port_edit_screen.dart';
import 'package:pandive/features/sites/screens/site_edit_screen.dart';
import 'package:pandive/features/sites/screens/site_info_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/new_dive.dart';

void main() {
  late Directory tmp;
  late DivemateDb db;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pandive_edit_keeps');
    final path = '${tmp.path}/a.ddb';
    DivemateDb.createEmpty(path).close();
    db = DivemateDb.open(path);
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<Object?>(builder: (_) => screen)),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
  }

  group('sites', () {
    test('changing only the country keeps the place on its dives', () {
      final site = db.createSite(SiteDraft(name: 'Medes', country: 'X'));
      final dive = newDive(db, DateTime(2024, 6, 1, 10),
          place: 'Medes', country: 'X', placeId: site);
      SiteDraft stored() => SiteDraft.of(db.getSite(site)!);
      db.updateSite(site, stored().copyWith(country: 'Spain'));
      expect(db.getDive(dive)!.place, 'Medes');
      expect(db.getDive(dive)!.country, 'Spain');
      db.updateSite(site, stored().copyWith(name: 'Illes Medes'));
      expect(db.getDive(dive)!.place, 'Illes Medes');
      expect(db.getDive(dive)!.country, 'Spain');
    });

    test('the list carries every field the editor writes back', () {
      db.createSite(SiteDraft(
        name: 'Medes', waterName: 'Mediterranean', notes: 'Strong current',
      ));
      final listed = db.listSites().single;
      expect(listed.waterName, 'Mediterranean');
      expect(listed.notes, 'Strong current');
      // Changing something else keeps them (as the sites import does).
      db.updateSite(listed.id, SiteDraft.of(listed).copyWith(region: 'Girona'));
      expect(db.getSite(listed.id)!.notes, 'Strong current');
    });

    testWidgets('notes are written, shown on the site and its dives, and cleared',
        (tester) async {
      final id = db.createSite(const SiteDraft(name: 'Medes'));
      final dive = newDive(db, DateTime(2024, 6, 1, 10),
          place: 'Medes', placeId: id);
      await show(
          tester,
          SiteInfoScreen(db: db, sites: [db.getSite(id)!], initialIndex: 0));
      expect(find.text('Notes'), findsNothing);
      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, 'Notes');
      await tester.enterText(field, 'Strong current\nBuoy at 5 m');
      await save(tester);
      expect(find.text('Strong current\nBuoy at 5 m'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      await tester.enterText(field, ' ');
      await save(tester);
      expect(find.text('Notes'), findsNothing);
      expect(db.getSite(id)!.notes, isNull);

      db.updateSite(id, const SiteDraft(name: 'Medes', notes: 'Boat traffic'));
      await tester.pumpWidget(const SizedBox());
      await show(tester,
          DiveDetailScreen(db: db, dives: [db.getDive(dive)!], initialIndex: 0));
      expect(find.text('Site notes'), findsOneWidget);
      expect(find.text('Boat traffic'), findsOneWidget);
    });

    testWidgets('a coordinate typed with a decimal comma is saved',
        (tester) async {
      final id = db.createSite(SiteDraft(name: 'Medes'));
      await show(tester, SiteEditScreen(db: db, site: db.getSite(id)));
      await tester.enterText(find.byType(TextField).at(4), '42,05');
      await tester.enterText(find.byType(TextField).at(5), '3,22');
      await save(tester);
      expect(db.getSite(id)!.lat, closeTo(42.05, 1e-6));
      expect(db.getSite(id)!.lon, closeTo(3.22, 1e-6));
    });

    testWidgets('a site needs a name: clearing it stops the save',
        (tester) async {
      final id = db.createSite(const SiteDraft(name: 'Medes'));
      await show(tester, SiteEditScreen(db: db, site: db.getSite(id)));
      await tester.enterText(find.byType(TextField).first, ' ');
      await save(tester);
      expect(find.byType(SiteEditScreen), findsOneWidget);
      expect(db.getSite(id)!.name, 'Medes');
    });

    testWidgets('an unreadable coordinate stops the save', (tester) async {
      final id = db.createSite(SiteDraft(name: 'Medes', lat: 42.05, lon: 3.22));
      await show(tester, SiteEditScreen(db: db, site: db.getSite(id)));
      await tester.enterText(find.byType(TextField).at(4), 'north');
      await save(tester);
      expect(find.byType(SiteEditScreen), findsOneWidget);
      expect(db.getSite(id)!.lat, closeTo(42.05, 1e-6));
    });
  });

  group('ports', () {
    testWidgets('an unreadable coordinate stops the save', (tester) async {
      final id = db.createPort('Estartit', lat: 42.05, lon: 3.2);
      final port = db.listPorts().single;
      await show(tester, PortEditScreen(db: db, port: port));
      await tester.enterText(find.byType(TextField).at(1), 'north');
      await save(tester);
      expect(find.byType(PortEditScreen), findsOneWidget);
      expect(db.listPorts().singleWhere((p) => p.id == id).lat, 42.05);
    });
  });

  group('dives', () {
    testWidgets('editing keeps place and buddy text that is not linked',
        (tester) async {
      final id = newDive(db, DateTime(2024, 6, 1, 10),
          place: 'Old reef', country: 'Spain', buddy: 'Anna');
      await show(tester, DiveEditorScreen(db: db, dive: db.getDive(id)!));
      await save(tester);
      expect(find.byType(DiveEditorScreen), findsNothing);
      final d = db.getDive(id)!;
      expect(d.place, 'Old reef');
      expect(d.country, 'Spain');
      expect(d.buddy, 'Anna');
    });

    /// The raw Logbook row and Tank rows of dive [id].
    (Map<String, Object?>, List<Map<String, Object?>>) raw(int id) {
      final c = sqlite3.open('${tmp.path}/a.ddb');
      try {
        return (
          Map.of(c.select('SELECT * FROM Logbook WHERE ID=?', [id]).single),
          [
            for (final r in c.select('SELECT * FROM Tank WHERE LogID=?', [id]))
              Map.of(r),
          ],
        );
      } finally {
        c.close();
      }
    }

    testWidgets('saving without changes leaves the dive as it was',
        (tester) async {
      final site = db.createSite(SiteDraft(name: 'Medes'));
      final id = newDive(db, DateTime(2024, 6, 1, 10),
          place: 'Medes', placeId: site, maxDepth: 21.37, avgDepth: 11.123,
          durationMin: 56.78, waterTemp: 17.5, weight: 6, rating: 4);
      db.setDiveTanks(id, const [Cylinder(size: 12, pressureStart: 200)]);
      sqlite3.open('${tmp.path}/a.ddb')
        ..execute("UPDATE Logbook SET Entrytime='10:00:35', Updated='x' "
            'WHERE ID=?', [id])
        ..close();
      final before = raw(id);
      await show(tester, DiveEditorScreen(db: db, dive: db.getDive(id)!));
      await save(tester);
      expect(find.byType(DiveEditorScreen), findsNothing);
      final after = raw(id);
      expect(after.$1, before.$1);
      expect(after.$2, before.$2);
    });

    testWidgets('editing from the detail screen shows the change',
        (tester) async {
      final id =
          newDive(db, DateTime(2024, 6, 1, 10), maxDepth: 20);
      await show(tester,
          DiveDetailScreen(db: db, dives: [db.getDive(id)!], initialIndex: 0));
      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      final label = AppLocalizations.of(
              tester.element(find.byType(DiveEditorScreen))).fieldMaxDepthM;
      await tester.enterText(find.widgetWithText(TextField, label), '33.3');
      await save(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(DiveEditorScreen), findsNothing);
      expect(find.textContaining('33.3'), findsWidgets);
    });

    testWidgets('a dive without a date is not given one', (tester) async {
      final id = newDive(db, DateTime(2024, 6, 1, 10));
      sqlite3.open('${tmp.path}/a.ddb')
        ..execute('UPDATE Logbook SET Divedate=NULL, Entrytime=NULL')
        ..close();
      await show(tester, DiveEditorScreen(db: db, dive: db.getDive(id)!));
      await save(tester);
      expect(db.getDive(id)!.date, isNull);
    });

    testWidgets('a surface interval that is not one is not stored',
        (tester) async {
      final id = newDive(db, DateTime(2024, 6, 1, 10));
      for (final (typed, stored) in [('01:05', '1:05'), ('an hour', null)]) {
        await show(tester, DiveEditorScreen(db: db, dive: db.getDive(id)!));
        final label = AppLocalizations.of(
                tester.element(find.byType(DiveEditorScreen))).fieldSurfaceInt;
        final field = find.widgetWithText(TextField, label);
        await tester.ensureVisible(field);
        await tester.enterText(field, typed);
        await save(tester);
        expect(db.getDive(id)!.surfaceInterval, stored);
      }
    });

    testWidgets('a changed field is saved and the rest stays', (tester) async {
      final id = newDive(db, DateTime(2024, 6, 1, 10), maxDepth: 20, durationMin: 56.78);
      await show(tester, DiveEditorScreen(db: db, dive: db.getDive(id)!));
      final label = AppLocalizations.of(
              tester.element(find.byType(DiveEditorScreen))).fieldMaxDepthM;
      await tester.enterText(find.widgetWithText(TextField, label), '22,5');
      await save(tester);
      expect(db.getDive(id)!.maxDepth, 22.5);
      expect(db.getDive(id)!.durationMin, 56.78);
    });

    testWidgets('if saving fails nothing is half written', (tester) async {
      final id = newDive(db, DateTime(2024, 6, 1, 10), maxDepth: 20);
      final tag = db.findOrCreateTag('wreck');
      db.setDiveTags(id, [tag]);
      sqlite3.open('${tmp.path}/a.ddb')
        ..execute('CREATE TRIGGER boom BEFORE INSERT ON Tank '
            "BEGIN SELECT RAISE(ABORT, 'boom'); END")
        ..close();
      db.createDiveType('Boat', const [Cylinder(size: 12)]);
      await show(tester, DiveEditorScreen(db: db, dive: db.getDive(id)!));
      final t = AppLocalizations.of(tester.element(find.byType(DiveEditorScreen)));
      await tester.enterText(
          find.widgetWithText(TextField, t.fieldMaxDepthM), '22');
      await tester.tap(find.byType(DiveTypePickerField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Boat').last);
      await tester.pumpAndSettle();
      await save(tester);
      expect(find.byType(DiveEditorScreen), findsOneWidget);
      expect(db.getDive(id)!.maxDepth, 20);
      expect(db.getDive(id)!.diveType, isNull);
    });

    testWidgets('a new dive keeps the surface interval', (tester) async {
      await show(tester, DiveEditorScreen(db: db));
      final label = AppLocalizations.of(
              tester.element(find.byType(DiveEditorScreen))).fieldSurfaceInt;
      await tester.enterText(find.widgetWithText(TextField, label), '1:30');
      await save(tester);
      expect(db.listDives().single.surfaceInterval, '1:30');
    });
  });
}
