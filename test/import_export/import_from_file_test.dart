// Files opened with the app, from choosing by content to what stays in the
// logbook, and filling dives from a buddy's logbook.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/import/logic/import_from_file.dart';
import 'package:pandive/features/import/logic/review_ddb_import.dart';
import 'package:pandive/features/import/screens/fill_from_ddb_screen.dart';
import 'package:pandive/features/import/screens/import_dives_screen.dart';
import 'package:pandive/features/import/screens/import_ssi_screen.dart';
import 'package:pandive/features/import/screens/preview_ddb_screen.dart';
import 'package:pandive/features/sites/screens/import_sites_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';
import '../support/wait_for.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  late Directory tmp;
  setUp(() {
    db = tempLogbook();
    tmp = Directory.systemTemp.createTempSync('pandive_files');
    addTearDown(() => tmp.deleteSync(recursive: true));
    useAppDir(tmp);
  });

  String file(String content) =>
      (File('${tmp.path}/shared')..writeAsStringSync(content)).path;

  bool shown(Finder f) => f.evaluate().isNotEmpty;

  /// Opens the shared [content] and waits for [end] on screen.
  Future<void> open(WidgetTester tester, String content, Finder end) async {
    final path = file(content);
    await pumpAndGo(tester,
        (c) => openIncomingFile(c, db, path, (_) => fail('not a logbook')),
        settle: false);
    await waitUntil(tester, () => shown(end));
  }

  testWidgets('a dive file ends with its dives in the logbook',
      (tester) async {
    await open(
        tester,
        "<divelog><dives><dive date='2024-05-02' time='10:00:00' "
        "duration='50:00 min'/></dives></divelog>",
        find.byType(ImportDivesScreen));
    await tapOn(tester, find.byType(FilledButton));
    await tester.tap(find.text(t.importDivesAction).last);
    await waitUntil(tester, () => shown(find.byType(SnackBar)));
    expect(find.text(t.importSubsurfaceResult(1)), findsOne);
    expect(db.listDives().single.date, DateTime(2024, 5, 2, 10));
  }, variant: onLinux);

  testWidgets('a list of sites opens its review', (tester) async {
    await open(tester, '[{"name":"Medes","country":"Spain"}]',
        find.byType(ImportSitesScreen));
    await tapOn(tester, find.byType(FilledButton));
    await tapText(tester, t.importSites);
    expect(find.text(t.importResult(1)), findsOne);
    expect(db.listSites().single.name, 'Medes');
  }, variant: onLinux);

  testWidgets('an SSI file opens its review', (tester) async {
    await open(
        tester,
        'n,site,country,date,activity,specialty,type,time,depth,buddy\n'
        '"1","Medes","España","15. Apr 2026 19:59","Buceo","Barco","Ocio",'
        '"56 min","21 m","Ana"\n',
        find.byType(ImportSsiScreen));
    expect(find.textContaining('Medes'), findsWidgets);
  }, variant: onLinux);

  testWidgets('says how many rows it could not read', (tester) async {
    const header =
        'n,site,country,date,activity,specialty,type,time,depth,buddy\n';
    const bad = '"2","Boreas","España","someday","Buceo","","","","",""\n';
    await open(
        tester,
        '$header"1","Medes","España","15. Apr 2026 19:59","Buceo","Barco",'
        '"Ocio","56 min","21 m","Ana"\n$bad',
        find.byType(ImportSsiScreen));
    expect(find.text(t.importUnreadable(1)), findsOne);
    await tester.pumpWidget(const SizedBox());
    await open(tester, '$header$bad', find.text(t.importUnreadable(1)));
    expect(find.byType(ImportSsiScreen), findsNothing);
  }, variant: onLinux);

  testWidgets('says when there is nothing in it', (tester) async {
    await open(tester, '[]', find.text(t.nothingToImport));
    expect(db.listSites(), isEmpty);
  }, variant: onLinux);

  testWidgets('says when it cannot be read', (tester) async {
    await open(tester, '[{"name": ', find.textContaining('FormatException'));
    expect(db.listSites(), isEmpty);
  }, variant: onLinux);

  group("a buddy's logbook", () {
    late String other;
    late int mine;
    setUp(() {
      final when = DateTime(2024, 6, 1, 10);
      mine = newDive(db, when);
      newDive(db, DateTime(2023, 1, 1, 9)); // they weren't there
      other = '${tmp.path}/other.ddb';
      final src = DivemateDb.createEmpty(other);
      newDive(src, when.add(const Duration(minutes: 5)),
          place: 'Cova Negra', country: 'Spain');
      src.close();
    });

    testWidgets('fills the site and adds the buddy to the ticked dives',
        (tester) async {
      await pumpAndGo(tester, (c) => openFillFromDdb(c, db, sourcePath: other),
          settle: false);
      await waitUntil(tester, () => shown(find.byType(FillFromDdbScreen)));
      expect(find.text('01/06/2024'), findsOne);
      expect(find.text('01/01/2023'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Ana');
      await tapText(tester, '2024'); // the whole year
      await tapOn(tester, find.byType(FilledButton));
      await tester.tap(find.text(t.fillAction).last);
      await waitUntil(tester, () => shown(find.byType(SnackBar)));
      expect(find.text(t.fillResult(1)), findsOne);
      expect(db.getDive(mine)!.place, 'Cova Negra');
      expect(db.diveBuddies(mine).single.name, 'Ana');
      expect(File('${tmp.path}/source.ddb').existsSync(), false);
    }, variant: onLinux);

    testWidgets('its preview imports the dives', (tester) async {
      final settings = (await tester.runAsync(testSettings))!;
      await pumpAndGo(
          tester,
          (c) => Navigator.of(c).push(MaterialPageRoute<void>(
              builder: (_) => PreviewDdbScreen(
                  path: other,
                  settings: settings,
                  db: db,
                  onReplace: (_) => fail('not asked')))));
      expect(find.textContaining('Cova Negra'), findsWidgets);
      await tapText(tester, t.useDdb);
      await tester.tap(find.text(t.useDdbImport));
      await waitUntil(tester, () => shown(find.byType(ImportDivesScreen)));
    }, variant: onLinux);

    testWidgets('replacing with it asks first', (tester) async {
      final settings = (await tester.runAsync(testSettings))!;
      String? replaced;
      await pumpAndGo(
          tester,
          (c) => Navigator.of(c).push(MaterialPageRoute<void>(
              builder: (_) => PreviewDdbScreen(
                  path: other,
                  settings: settings,
                  db: db,
                  onReplace: (p) async => replaced = p))));
      await tapText(tester, t.useDdb);
      await tapText(tester, t.useDdbReplace);
      expect(find.text(t.replaceDbConfirm), findsOne);
      expect(replaced, isNull);
      await tapText(tester, t.replaceDb);
      expect(replaced, other);
      expect(find.byType(PreviewDdbScreen), findsNothing);
    }, variant: onLinux);
  });

  testWidgets('a logbook that cannot be copied is told, and stays on screen',
      (tester) async {
    final path = '${tmp.path}/other.ddb';
    DivemateDb.createEmpty(path).close();
    final settings = (await tester.runAsync(testSettings))!;
    await pumpScreen(
        tester,
        PreviewDdbScreen(
            path: path,
            settings: settings,
            db: db,
            onReplace: (_) async => throw const FileSystemException('full')));
    await tapText(tester, t.useDdb);
    await tapText(tester, t.useDdbReplace);
    await tapText(tester, t.replaceDb);
    expect(find.textContaining('full'), findsOne);
    expect(find.byType(PreviewDdbScreen), findsOne);
  }, variant: onLinux);

  testWidgets('previewing something else says it is not a logbook',
      (tester) async {
    final settings = (await tester.runAsync(testSettings))!;
    await pumpScreen(
        tester,
        PreviewDdbScreen(
            path: file('hello'), settings: settings, db: db, onReplace: (_) async {}));
    expect(find.text(t.invalidDb), findsOne);
    expect(find.text(t.useDdb), findsNothing);
  }, variant: onLinux);

  testWidgets('dives of another logbook: only the ticked ones, then a summary',
      (tester) async {
    final from = tempLogbook();
    newDive(from, DateTime(2024, 5, 1, 10), place: 'Medes');
    newDive(from, DateTime(2024, 5, 2, 10), place: 'Tossa');
    newDive(db, DateTime(2024, 5, 1, 10), place: 'Medes');
    await pumpAndGo(tester, (c) => reviewDdbImport(c, from: from, to: db),
        settle: false);
    await waitUntil(tester, () => shown(find.byType(ImportDivesScreen)));
    await tapOn(tester, find.byType(FilledButton));
    await tester.tap(find.text(t.importDivesAction).last);
    await waitUntil(tester, () => shown(find.text(t.importSummaryTitle)));
    expect(find.text(t.importSummaryImported(1)), findsOne);
    expect(find.text(t.importSummaryNewSites(1)), findsOne);
    await tapText(tester, 'OK');
    expect(find.byType(ImportDivesScreen), findsNothing);
    expect([for (final d in db.listDives()) d.place], ['Tossa', 'Medes']);
  }, variant: onLinux);
}
