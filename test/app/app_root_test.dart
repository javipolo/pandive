// Which screen the app starts on, and what happens to the logbook files.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/app.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/home/screens/home_screen.dart';
import 'package:pandive/features/load_db/screens/load_db_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/wait_for.dart';

void main() {
  final t = AppLocalizationsEn();
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('pandive_root');
    addTearDown(() => dir.deleteSync(recursive: true));
    useAppDir(dir);
  });

  Future<Settings> start(WidgetTester tester, {String? path}) async {
    final settings = await testSettings();
    await settings.setDbPath(path);
    await tester.pumpWidget(PandiveApp(settings: settings));
    return settings;
  }

  bool shows(Type screen) => find.byType(screen).evaluate().isNotEmpty;

  testWidgets('the first start creates an empty logbook', (tester) async {
    final settings = await start(tester);
    await waitUntil(tester, () => shows(HomeScreen));
    expect(settings.dbPath, '${dir.path}/logbook.ddb');
    expect(File(settings.dbPath!).existsSync(), isTrue);
  }, variant: onLinux);

  testWidgets('opens the logbook of last time', (tester) async {
    final path = '${dir.path}/mine.ddb';
    final db = DivemateDb.createEmpty(path);
    newDive(db, DateTime(2024), place: 'Medes');
    db.close();
    await start(tester, path: path);
    await tester.pumpAndSettle();
    expect(find.text('Medes'), findsOneWidget);
  }, variant: onLinux);

  testWidgets('a file that is no logbook is left alone and explained',
      (tester) async {
    final file = File('${dir.path}/mine.ddb')
      ..writeAsStringSync('not a logbook, but maybe somebody needs it');
    await start(tester, path: file.path);
    await tester.pumpAndSettle();
    expect(find.byType(LoadDbScreen), findsOneWidget);
    expect(find.text(t.invalidDb), findsOneWidget);
    expect(file.readAsStringSync(), startsWith('not a logbook'));
  }, variant: onLinux);

  testWidgets('"change database" offers a new one and keeps the old file',
      (tester) async {
    final settings = await start(tester);
    await waitUntil(tester, () => shows(HomeScreen));
    final old = settings.dbPath!;
    tester.widget<HomeScreen>(find.byType(HomeScreen)).onChangeDb();
    await waitUntil(tester, () => shows(LoadDbScreen));
    await tester.tap(find.text(t.createNewDb));
    await waitUntil(tester, () => shows(HomeScreen));
    expect(settings.dbPath, isNot(old));
    expect(File(old).existsSync(), isTrue);
    expect(File(settings.dbPath!).existsSync(), isTrue);
  }, variant: onLinux);

  group('with a logbook open', () {
    late Settings settings;
    HomeScreen home(WidgetTester tester) =>
        tester.widget<HomeScreen>(find.byType(HomeScreen));

    /// A logbook file with one dive at [place].
    File logbook(String place) {
      final path = '${dir.path}/$place.ddb';
      final db = DivemateDb.createEmpty(path);
      newDive(db, DateTime(2024), place: place);
      db.close();
      return File(path);
    }

    Future<void> open(WidgetTester tester) async {
      settings = await start(tester, path: logbook('Mine').path);
      await tester.pumpAndSettle();
    }

    testWidgets('a version from Drive takes its place in the same file',
        (tester) async {
      await open(tester);
      final bytes = logbook('Theirs').readAsBytesSync();
      home(tester).onReplaceContent(bytes).ignore();
      await waitUntil(
          tester, () => find.text('Theirs').evaluate().isNotEmpty);
      expect(settings.dbPath, '${dir.path}/Mine.ddb');
      expect(find.text('Mine'), findsNothing);
    }, variant: onLinux);

    testWidgets('something that is no logbook leaves it as it was',
        (tester) async {
      await open(tester);
      Object? error;
      home(tester)
          .onReplaceContent([1, 2, 3]).catchError((Object e) => error = e);
      await waitUntil(tester, () => error != null);
      expect(find.text('Mine'), findsOne);
    }, variant: onLinux);

    testWidgets('another file is copied, and is not taken for the synced one',
        (tester) async {
      await open(tester);
      await settings.setSyncBase('md5', 'stamp', fileId: 'id');
      final other = logbook('Other');
      home(tester).onReplaceDb(other.path).ignore();
      await waitUntil(tester, () => find.text('Other').evaluate().isNotEmpty);
      expect(settings.dbPath, isNot(other.path));
      expect(settings.syncBaseMd5, isNull);
      expect(File('${dir.path}/Mine.ddb').existsSync(), isTrue);
    }, variant: onLinux);
  });
}
