// Restoring a backup: what it asks before replacing the logbook.
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/drive/backup_util.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/features/backup/widgets/restore_list.dart';
import 'package:pandive/l10n/app_localizations_en.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/fake_drive.dart';
import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/wait_for.dart';

void main() {
  final t = AppLocalizationsEn();
  late Directory tmp;
  late FakeDrive fake;
  late String current;
  List<int>? restored;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pandive_restore');
    addTearDown(() => tmp.deleteSync(recursive: true));
    useAppDir(tmp);
    fake = FakeDrive();
    current = '${tmp.path}/current.ddb';
    restored = null;
  });

  /// A logbook at [path] last written at [stamp].
  List<int> logbook(String path, String stamp) {
    final db = DivemateDb.createEmpty(path);
    newDive(db, DateTime(2024, 1, 1, 10));
    db.close();
    sqlite3.open(path)
      ..execute("UPDATE PandiveMeta SET Value=? WHERE Key='lastWriteUtc'", [stamp])
      ..close();
    return File(path).readAsBytesSync();
  }

  Future<void> choose(WidgetTester tester) async {
    final settings =
        (await tester.runAsync(() => testSettings({'db_path': current})))!;
    await pumpScreen(
        tester,
        Scaffold(
            body: RestoreList(
                svc: DriveBackupService.withApi(fake.api),
                settings: settings,
                onReplaceContent: (b) async => restored = b)),
        settle: false);
    await waitUntil(tester, () => find.text(t.latest).evaluate().isNotEmpty);
    await tapText(tester, t.latest);
    await tester.tap(find.text(t.restore).last);
  }

  testWidgets('restores a newer backup without more questions',
      (tester) async {
    logbook(current, '2024-01-01T00:00:00Z');
    final bytes = logbook('${tmp.path}/b.ddb', '2025-01-01T00:00:00Z');
    fake.put(latestBackupName, GZipEncoder().encodeBytes(bytes));
    await choose(tester);
    await waitUntil(tester, () => restored != null);
    expect(restored, bytes);
    expect(find.text(t.restoreDone), findsOne);
  }, variant: onLinux);

  testWidgets('an older backup warns, and saying no leaves all as it is',
      (tester) async {
    logbook(current, '2025-01-01T00:00:00Z');
    fake.put(latestBackupName,
        GZipEncoder().encodeBytes(logbook('${tmp.path}/b.ddb', '2024-01-01T00:00:00Z')));
    await choose(tester);
    await waitUntil(
        tester, () => find.text(t.restoreAnyway).evaluate().isNotEmpty);
    await tapText(tester, t.cancel);
    expect(restored, isNull);
  }, variant: onLinux);

  testWidgets('something that is not a logbook is not restored',
      (tester) async {
    logbook(current, '2025-01-01T00:00:00Z');
    fake.put(latestBackupName, 'garbage'.codeUnits);
    await choose(tester);
    await waitUntil(tester, () => find.byType(SnackBar).evaluate().isNotEmpty);
    expect(restored, isNull);
  }, variant: onLinux);
}
