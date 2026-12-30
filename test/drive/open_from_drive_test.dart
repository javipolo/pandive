// Starting from Google Drive, and the upload that runs with the app closed.
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/drive/backup_util.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/sync_upload.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/load_db/logic/open_from_drive.dart';

import '../support/fake_drive.dart';
import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/wait_for.dart';

void main() {
  late Directory tmp;
  late FakeDrive fake;
  late DriveBackupService svc;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pandive_open_drive');
    addTearDown(() => tmp.deleteSync(recursive: true));
    fake = FakeDrive();
    svc = DriveBackupService.withApi(fake.api);
  });

  /// A logbook at `name.ddb` with a dive at [name], as Drive keeps it.
  List<int> logbook(String name) {
    final path = '${tmp.path}/$name.ddb';
    final db = DivemateDb.createEmpty(path);
    newDive(db, DateTime(2024, 1, 1, 10), place: name);
    db.close();
    return GZipEncoder().encodeBytes(File(path).readAsBytesSync());
  }

  group('opening from Drive', () {
    late Settings settings;
    Future<String?> open(WidgetTester tester) async {
      useAppDir(tmp);
      settings = (await tester.runAsync(() => testSettings(
          {'sync_enabled': true, 'sync_base_md5': 'old'})))!;
      String? path;
      var done = false;
      await pumpAndGo(tester, (c) async {
        path = await openFromDrive(c, settings, svc);
        done = true;
      }, settle: false);
      await waitUntil(tester, () => done);
      return path;
    }

    String? place(String path) {
      final db = DivemateDb.open(path);
      addTearDown(db.close);
      return db.listDives().single.place;
    }

    testWidgets('the synced logbook goes on syncing', (tester) async {
      fake.put(syncFileName, logbook('Synced'));
      fake.put(latestBackupName, logbook('Backup')); // same date
      final path = await open(tester);
      expect(place(path!), 'Synced');
      expect(settings.syncEnabled, true);
      expect(settings.syncBaseMd5, isNot('old'));
      expect(settings.syncBaseStamp, isNotNull);
    }, variant: onLinux);

    testWidgets('a backup does not: it would overwrite the synced one',
        (tester) async {
      fake.put(latestBackupName, logbook('Backup'));
      final path = await open(tester);
      expect(place(path!), 'Backup');
      expect(settings.syncEnabled, false);
      expect(settings.syncBaseMd5, isNull);
    }, variant: onLinux);

    testWidgets('nothing on Drive changes nothing', (tester) async {
      expect(await open(tester), isNull);
      expect(settings.syncBaseMd5, 'old');
    }, variant: onLinux);
  });

  group('upload with the app closed', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Settings settings;
    late String path;
    setUp(() async {
      useAppDir(tmp);
      logbook('Mine');
      path = '${tmp.path}/Mine.ddb';
      settings = await testSettings({'sync_enabled': true, 'db_path': path});
    });

    void edit() {
      final db = DivemateDb.open(path);
      newDive(db, DateTime(2024, 1, 2, 10));
      db.close();
    }

    test('uploads what changed here, once', () async {
      await syncUploadInBackground(settings, svc);
      final first = fake.named(syncFileName)!.bytes;
      await syncUploadInBackground(settings, svc);
      expect(fake.named(syncFileName)!.bytes, same(first));
      edit();
      await syncUploadInBackground(settings, svc);
      expect(fake.named(syncFileName)!.bytes, isNot(first));
    });

    test('leaves a divergence for the app to ask about', () async {
      await syncUploadInBackground(settings, svc);
      final theirs = fake.named(syncFileName)!.bytes = logbook('Theirs');
      edit();
      await syncUploadInBackground(settings, svc);
      expect(fake.named(syncFileName)!.bytes, theirs);
    });

    test('does nothing with sync off', () async {
      await settings.setSyncEnabled(false);
      await syncUploadInBackground(settings, svc);
      expect(fake.files, isEmpty);
    });
  });
}
