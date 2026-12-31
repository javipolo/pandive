// The first screen, with no logbook yet.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/load_db/screens/load_db_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/fake_file_picker.dart';
import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/wait_for.dart';

void main() {
  final t = AppLocalizationsEn();
  late Directory dir;
  late Settings settings;
  String? loaded;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('pandive_load');
    addTearDown(() => dir.deleteSync(recursive: true));
    loaded = null;
  });

  Future<void> open(WidgetTester tester, {DbLoadError? error}) async {
    useAppDir(dir);
    settings = (await tester.runAsync(() => testSettings(
        {'sync_enabled': true, 'sync_base_md5': 'old'})))!;
    await pumpScreen(
        tester,
        LoadDbScreen(
            settings: settings,
            error: error,
            errorDetail: 'disk I/O',
            onLoaded: (p) async => loaded = p));
  }

  testWidgets('a new logbook is empty and does not sync over the one on Drive',
      (tester) async {
    await open(tester);
    await tester.tap(find.text(t.createNewDb));
    await waitUntil(tester, () => loaded != null, settle: false);
    final db = DivemateDb.open(loaded!);
    addTearDown(db.close);
    expect(db.listDives(), isEmpty);
    expect(settings.syncEnabled, false);
  }, variant: onLinux);

  testWidgets('opens a copy of the picked logbook, not the file itself',
      (tester) async {
    final file = File('${dir.path}/elsewhere/mine.ddb')
      ..parent.createSync();
    final mine = DivemateDb.createEmpty(file.path);
    newDive(mine, DateTime(2024, 5, 1, 10));
    mine.close();
    FakeFilePicker().picked = file;
    await open(tester);
    await tester.tap(find.text(t.pickFile));
    await waitUntil(tester, () => loaded != null, settle: false);
    expect(loaded, isNot(file.path));
    final db = DivemateDb.open(loaded!);
    addTearDown(db.close);
    expect(db.listDives(), hasLength(1));
    expect(settings.syncEnabled, false);
  }, variant: onLinux);

  testWidgets('a file that is not a logbook is refused; cancelling is not an '
      'error', (tester) async {
    final picker = FakeFilePicker();
    await open(tester);
    await tapText(tester, t.pickFile);
    expect(find.text(t.invalidDb), findsNothing);
    picker.picked = File('${dir.path}/notes.txt')..writeAsStringSync('hello');
    await tester.tap(find.text(t.pickFile));
    await waitUntil(
        tester, () => find.text(t.invalidDb).evaluate().isNotEmpty);
    expect(loaded, isNull);
    expect(settings.syncEnabled, true);
  }, variant: onLinux);

  testWidgets('imports a Subsurface file into a new logbook', (tester) async {
    final file = File('${dir.path}/dives.ssrf');
    FakeFilePicker().picked = file;
    await open(tester);
    file.writeAsStringSync('<divelog><dives></dives></divelog>');
    await tester.tap(find.text(t.importSubsurface));
    await waitUntil(
        tester, () => find.text(t.nothingToImport).evaluate().isNotEmpty);
    expect(loaded, isNull);

    file.writeAsStringSync('<divelog><dives>'
        "<dive date='2024-05-01' time='10:00:00' duration='40:00 min'>"
        "<divecomputer><depth max='18.0 m'/></divecomputer></dive>"
        '</dives></divelog>');
    await tester.tap(find.text(t.importSubsurface));
    await waitUntil(tester, () => loaded != null, settle: false);
    final db = DivemateDb.open(loaded!);
    addTearDown(db.close);
    expect(db.listDives().single.maxDepth, 18);
  }, variant: onLinux);

  testWidgets('says why the last logbook did not open', (tester) async {
    await open(tester, error: DbLoadError.openFailed);
    expect(find.text(t.dbOpenFailed('disk I/O')), findsOne);
    await open(tester, error: DbLoadError.invalid);
    expect(find.text(t.invalidDb), findsOne);
  }, variant: onLinux);
}
