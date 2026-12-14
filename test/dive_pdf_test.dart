// PDF of a dive: it builds with every field, with none and with long notes;
// the map image is composed from tiles and is optional (offline).
// With PANDIVE_PDF=<path> it saves a full PDF (real map) for review.
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/services/map_snapshot.dart';
import 'package:pandive/core/theme/app_theme.dart';
import 'package:pandive/core/widgets/profile_chart.dart';
import 'package:pandive/core/widgets/render_png.dart';
import 'package:pandive/features/dives/logic/dive_pdf.dart';
import 'package:pandive/features/dives/logic/dive_pdf_parts.dart';
import 'package:pandive/features/dives/logic/dive_file_name.dart';
import 'package:pandive/features/dives/screens/dive_detail_screen.dart';
import 'package:pandive/features/dives/widgets/gas_segments.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:sqlite3/open.dart';

const _n = 50;
final _profile = DiveProfile(
  intervalSeconds: 60,
  timesMinutes: [for (var i = 0; i < _n; i++) i.toDouble()],
  depths: [
    for (var i = 0; i < _n; i++) i < 4 ? i * 8.0 : (_n - i) * 0.62,
  ],
  temps: [for (var i = 0; i < _n; i++) 15.0 + (i < 5 ? 5 - i : 0)],
  ceiling: [for (var i = 0; i < _n; i++) i > 25 && i < 40 ? 4.0 : 0],
  tts: [for (var i = 0; i < _n; i++) i > 25 && i < 40 ? 12 : null],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late DivemateDb db;
  final t = lookupAppLocalizations(const Locale('es'));

  setUpAll(() => initializeDateFormatting());

  setUp(() {
    open.overrideFor(
        OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
    tmp = Directory.systemTemp.createTempSync('pandive_pdf');
    db = DivemateDb.createEmpty('${tmp.path}/a.ddb');
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  Dive fullDive({String notes = 'Mero enorme a 25 m 🐟\r\nCorriente suave.'}) {
    db.importExternalDive(
      dateTime: DateTime(2026, 6, 1, 10, 30),
      placeName: 'Medas · El Dofí',
      lat: 42.0469,
      lon: 3.2264,
      comments: notes,
      buddies: ['Ana', 'Iñaki'],
      tagNames: ['cueva', 'reserva'],
      maxDepth: 28.5,
      durationMin: 49,
      airTemp: 22,
      country: 'España',
      computer: 'Shearwater Peregrine',
      cylinders: const [
        Cylinder(size: 15, pressureStart: 210, pressureEnd: 60, o2: 32),
        Cylinder(size: 11.1, o2: 50, name: 'Deco', material: TankMaterial.aluminium),
      ],
    );
    return db.listDives().first;
  }

  bool isPdf(Uint8List b) => String.fromCharCodes(b.take(5)) == '%PDF-';

  test('with all the data and with an empty dive', () async {
    expect(isPdf(await buildDivePdf(db: db, dive: fullDive(), t: t)), isTrue);
    expect(isPdf(await buildDivePdf(db: db, dive: const Dive(id: 999), t: t)),
        isTrue);
  });

  test('notes longer than a page', () async {
    final dive = fullDive(notes: 'Una frase bastante larga. ' * 600);
    expect(isPdf(await buildDivePdf(db: db, dive: dive, t: t)), isTrue);
  });

  test('table of samples longer than 20 pages', () async {
    db.importExternalDive(
      dateTime: DateTime(2026, 6, 2, 9),
      maxDepth: 20,
      durationMin: 60,
      samples: [
        for (var i = 0; i < 1800; i++) DiveSample(i * 2000, 20, 15, ndl: 40),
      ],
    );
    final dive = db.listDives().first;
    final without = await buildDivePdf(db: db, dive: dive, t: t);
    final withData = await buildDivePdf(db: db, dive: dive, t: t, withData: true);
    expect(db.diveProfile(dive.id)!.depths, hasLength(1800));
    expect(withData.length, greaterThan(without.length * 2));
  });

  test('file name, coordinates and unsupported characters', () {
    expect(
        diveFileName(
            Dive(id: 1, date: DateTime(2026, 4, 15), place: 'El Fitó / Nord'),
            'pdf'),
        'pandive_2026-04-15_El_Fitó_Nord.pdf');
    expect(diveFileName(const Dive(id: 1, number: 7), 'csv'), 'pandive_7.csv');
    expect(coordsText(42.0469, -3.2264),
        '42°02\'48.84"N  3°13\'35.04"W\n42.046900, -3.226400');
    expect(coordsText(null, 3), isNull);
    expect(pdfText('Mero 🐟\r\nok '), 'Mero \nok');
  });

  test('map: tiles around the point, null when offline', () async {
    expect(worldPixel(0, 0, 0), (128.0, 128.0));
    final tile = img.encodePng(img.Image(width: 256, height: 256));
    final urls = <String>[];
    final ok = MockClient((r) async {
      urls.add(r.url.path);
      // Place names are optional: their failure doesn't matter.
      if (r.url.path.contains('Reference')) return http.Response('', 500);
      return http.Response.bytes(tile, 200);
    });
    final png = await siteMapPng(0, 180, zoom: 3, width: 300, height: 200,
        client: ok);
    final image = img.decodePng(png!)!;
    expect((image.width, image.height), (300, 200));
    // On the antimeridian it needs tiles from both edges of the world.
    expect(urls.any((u) => u.endsWith('/3/4/7')), isTrue);
    expect(urls.any((u) => u.endsWith('/3/4/0')), isTrue);

    final offline =
        MockClient((_) async => throw const SocketException('offline'));
    expect(await siteMapPng(42, 3, client: offline), isNull);
  });

  testWidgets('from the detail button, offline', (tester) async {
    db.importExternalDive(
      dateTime: DateTime(2026, 6, 1, 10, 30),
      placeName: 'Medas',
      lat: 42.0469,
      lon: 3.2264,
      maxDepth: 20,
      durationMin: 30,
      samples: [
        for (var i = 0; i <= 30; i++)
          DiveSample(
              i * 60000, i == 0 || i == 30 ? 0 : 20, 15),
      ],
    );
    final shared = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(paths, (_) async => tmp.path);
    messenger.setMockMethodCallHandler(share, (call) async {
      shared.add((call.arguments as Map)['paths']);
      return 'ok';
    });
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(Brightness.dark),
      locale: const Locale('es'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: DiveDetailScreen(db: db, dives: db.listDives(), initialIndex: 0),
    ));
    await tester.tap(find.byTooltip(t.exportDive));
    await tester.pumpAndSettle();
    expect(find.text(t.exportCsv), findsOneWidget);
    await tester.tap(find.text(t.exportPdfData));
    await tester.pump();
    await tester.pump();
    expect(find.text(t.exporting), findsOneWidget);
    await tester.runAsync(() async {
      for (var i = 0; i < 400 && shared.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pump();
    expect(shared, hasLength(1));
    expect('${shared.single}', contains('pandive_2026-06-01_Medas.pdf'));
    // Tests have no network: exported without the map, and it says so.
    expect(find.text(t.pdfWithoutMap), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text(t.exporting), findsNothing);
  });

  testWidgets('review PDF', (tester) async {
    final out = Platform.environment['PANDIVE_PDF']!;
    final font = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await tester.runAsync(font.load);
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(Brightness.dark),
      locale: const Locale('es'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(),
    ));
    final context = tester.element(find.byType(Scaffold));
    Uint8List? chart;
    var done = false;
    await tester.runAsync(() async {
      final job = renderWidgetPng(
        context,
        Container(
          width: 760,
          height: 285,
          color: Colors.white,
          padding: const EdgeInsets.only(top: 8),
          child: ProfileChart(
              profile: _profile,
              gasChanges: const [GasChange(38, '11L Nitrox EAN50', Colors.green)]),
        ),
        theme: appTheme(Brightness.light),
        pixelRatio: 2.5,
      ).then((v) {
        chart = v;
        done = true;
      });
      while (!done) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await job;
      HttpOverrides.global = null;
      final map = await siteMapPng(42.0469, 3.2264);
      expect(chart, isNotNull);
      expect(map, isNotNull);
      File(out).writeAsBytesSync(await buildDivePdf(
          db: db, dive: fullDive(), t: t, chartPng: chart, mapPng: map));
    });
  }, skip: Platform.environment['PANDIVE_PDF'] == null);
}
