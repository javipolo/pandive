// Saving a site or a dive must not lose data the user didn't touch (or typed
// in a format the screen didn't expect).
import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/dives/screens/edit_dive_screen.dart';
import 'package:pandive/features/dives/screens/new_dive_screen.dart';
import 'package:pandive/features/sites/screens/site_edit_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:sqlite3/open.dart';

void main() {
  late Directory tmp;
  late DivemateDb db;

  setUp(() {
    open.overrideFor(
        OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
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
      final site = db.createSite({'Place': 'Medes', 'Country': 'X'});
      final dive = db.createDive(
          dateTime: DateTime(2024, 6, 1, 10),
          place: 'Medes', country: 'X', placeId: site);
      db.updateSite(site, {'Country': 'Spain'});
      expect(db.getDive(dive)!.place, 'Medes');
      expect(db.getDive(dive)!.country, 'Spain');
      db.updateSite(site, {'Place': 'Illes Medes'});
      expect(db.getDive(dive)!.place, 'Illes Medes');
      expect(db.getDive(dive)!.country, 'Spain');
    });

    test('the list carries every field the editor writes back', () {
      db.createSite({
        'Place': 'Medes', 'WaterName': 'Mediterranean', 'Difficulty': '3',
      });
      final listed = db.listSites().single;
      expect(listed.waterName, 'Mediterranean');
      expect(listed.difficulty, '3');
    });

    testWidgets('a coordinate typed with a decimal comma is saved',
        (tester) async {
      final id = db.createSite({'Place': 'Medes'});
      await show(tester, SiteEditScreen(db: db, site: db.getSite(id)));
      await tester.enterText(find.byType(TextField).at(4), '42,05');
      await tester.enterText(find.byType(TextField).at(5), '3,22');
      await save(tester);
      expect(db.getSite(id)!.lat, closeTo(42.05, 1e-6));
      expect(db.getSite(id)!.lon, closeTo(3.22, 1e-6));
    });

    testWidgets('an unreadable coordinate stops the save', (tester) async {
      final id = db.createSite({'Place': 'Medes', 'Lat': 42.05, 'Lon': 3.22});
      await show(tester, SiteEditScreen(db: db, site: db.getSite(id)));
      await tester.enterText(find.byType(TextField).at(4), 'north');
      await save(tester);
      expect(find.byType(SiteEditScreen), findsOneWidget);
      expect(db.getSite(id)!.lat, closeTo(42.05, 1e-6));
    });
  });

  group('dives', () {
    testWidgets('editing keeps place and buddy text that is not linked',
        (tester) async {
      final id = db.createDive(
          dateTime: DateTime(2024, 6, 1, 10),
          place: 'Old reef', country: 'Spain', buddy: 'Anna');
      await show(tester, EditDiveScreen(db: db, dive: db.getDive(id)!));
      await save(tester);
      expect(find.byType(EditDiveScreen), findsNothing);
      final d = db.getDive(id)!;
      expect(d.place, 'Old reef');
      expect(d.country, 'Spain');
      expect(d.buddy, 'Anna');
    });

    testWidgets('a new dive keeps the surface interval', (tester) async {
      await show(tester, NewDiveScreen(db: db));
      final label = AppLocalizations.of(
              tester.element(find.byType(NewDiveScreen))).fieldSurfaceInt;
      await tester.enterText(find.widgetWithText(TextField, label), '1:30');
      await save(tester);
      expect(db.listDives().single.surfaceInterval, '1:30');
    });
  });
}
