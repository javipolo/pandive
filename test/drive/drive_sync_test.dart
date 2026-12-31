// Backup, restore and sync against an in-memory Drive: what reaches Drive,
// what replaces the logbook, and what happens when something fails.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/services/drive/backup_util.dart';
import 'package:pandive/core/services/drive/backup_worker.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/services/drive/sync_upload.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/new_dive.dart';
import '../support/fake_drive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late String path;
  late Settings settings;
  late FakeDrive fake;
  late DriveBackupService svc;
  late DivemateDb db;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('pandive_drive');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => tmp.path);
    path = '${tmp.path}/logbook.ddb';
    DivemateDb.createEmpty(path).close();
    db = DivemateDb.open(path);
    newDive(db, DateTime(2024, 1, 1, 10), place: 'Mine');
    SharedPreferences.setMockInitialValues({});
    settings = await Settings.load();
    await settings.setDbPath(path);
    await settings.setSyncEnabled(true);
    fake = FakeDrive();
    svc = fake.service;
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  /// Content of another logbook with one dive at [place].
  List<int> logbook(String place) {
    final p = '${tmp.path}/other.ddb';
    final other = DivemateDb.createEmpty(p)
      ..importExternalDive(
          ExternalDive(when: DateTime(2024, 2, 2, 10), place: place))
      ..close();
    expect(other, isNotNull);
    final bytes = File(p).readAsBytesSync();
    File(p).deleteSync();
    return bytes;
  }

  SyncController controller({bool Function()? canAutoReplace}) {
    final c = SyncController(svc);
    c.attach(SyncHost(
      settings: settings,
      db: () => db,
      replace: (bytes) async {
        db.close();
        try {
          await replaceLogbookFile(path, bytes);
        } finally {
          db = DivemateDb.open(path);
        }
      },
      canAutoReplace: canAutoReplace ?? () => true,
    ));
    addTearDown(c.dispose);
    return c;
  }

  List<String?> places() => [for (final d in db.listDives()) d.place];

  group('replaceLogbookFile', () {
    test('a file that is not a logbook leaves the current one alone', () async {
      db.close();
      await expectLater(replaceLogbookFile(path, [1, 2, 3, 4]),
          throwsA(isA<InvalidLogbook>()));
      db = DivemateDb.open(path);
      expect(places(), ['Mine']);
      expect(File('$path.new').existsSync(), isFalse);
    });

    test('a locked logbook is not reported as an invalid one', () {
      final other = sqlite3.open(path)..execute('BEGIN EXCLUSIVE');
      addTearDown(other.close);
      expect(() => checkLogbookFile(path), throwsA(isA<SqliteException>()));
    });

    test('opening a file that is not a logbook does not modify it', () {
      final f = File('${tmp.path}/notes.txt')..writeAsStringSync('hello' * 200);
      expect(() => DivemateDb.open(f.path), throwsA(isA<InvalidLogbook>()));
      expect(f.readAsStringSync(), 'hello' * 200);
    });
  });

  group('backup', () {
    test('uploads latest and a dated copy, and lists them back', () async {
      await svc.backupNow(settings);
      final list = await svc.listBackups();
      expect(list, hasLength(2));
      expect(list.first.isLatest, isTrue);
      final bytes = await svc.downloadBackup(list.first.id);
      db.close();
      await replaceLogbookFile(path, bytes);
      db = DivemateDb.open(path);
      expect(places(), ['Mine']);
    });

    test('only backs up again if the logbook changed', () async {
      int copies() =>
          fake.files.where((f) => isTimestampedBackup(f.name)).length;
      await svc.backupIfChanged(settings);
      expect(copies(), 1);
      await svc.backupIfChanged(settings);
      expect(copies(), 1);
      newDive(db, DateTime(2024, 1, 2, 10));
      await svc.backupIfChanged(settings);
      expect(copies(), 2);
    });

    test('the daily one waits for its day, and only if it is on', () async {
      Future<int> after() async {
        await svc.backupIfNeeded(settings);
        return fake.files.where((f) => isTimestampedBackup(f.name)).length;
      }

      await settings.setAutoBackup(false);
      expect(await after(), 0);
      await settings.setAutoBackup(true);
      expect(await after(), 1);
      newDive(db, DateTime(2024, 1, 2, 10));
      expect(await after(), 1); // done today already
      await settings.setBackupState(
          'other',
          DateTime.now()
              .subtract(const Duration(hours: 25))
              .millisecondsSinceEpoch);
      expect(await after(), 2);
    });

    test('keeps the ten most recent copies, and what is not a copy', () async {
      fake.put(syncFileName, [1]).modified = DateTime.utc(2020);
      for (var day = 1; day <= 12; day++) {
        fake.put(backupFileName(DateTime(2025, 1, day)), [day]).modified =
            DateTime.utc(2025, 1, day);
      }
      await svc.uploadDiscarded([0]); // the thirteenth
      final names = [for (final f in fake.files) f.name];
      expect(names.where(isTimestampedBackup), hasLength(10));
      for (var day = 1; day <= 12; day++) {
        expect(names.contains(backupFileName(DateTime(2025, 1, day))), day > 3,
            reason: 'day $day');
      }
      expect(names, contains(syncFileName));
    });

    test('a network failure is thrown, not reported as an empty list', () async {
      fake.failure = const SocketException('down');
      await expectLater(svc.listBackups(), throwsA(isA<SocketException>()));
      await expectLater(svc.backupNow(settings), throwsA(isA<SocketException>()));
    });
  });

  group('sync', () {
    test('first device uploads; an edit uploads again', () async {
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.synced);
      final first = fake.named(syncFileName)!.bytes;
      newDive(db, DateTime(2024, 1, 2, 10));
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.synced);
      expect(fake.named(syncFileName)!.bytes, isNot(first));
    });

    test('changes only on Drive are downloaded', () async {
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      fake.named(syncFileName)!.bytes = GZipEncoder().encodeBytes(logbook('Theirs'));
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.synced);
      expect(places(), ['Theirs']);
    });

    test('with a screen open on top, the download waits', () async {
      final c = controller(canAutoReplace: () => false);
      await c.sync(SyncTrigger.reconnected);
      fake.named(syncFileName)!.bytes = GZipEncoder().encodeBytes(logbook('Theirs'));
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.pendingRemote);
      expect(places(), ['Mine']);
    });

    for (final keepLocal in [true, false]) {
      test('divergence keeping ${keepLocal ? 'mine' : 'theirs'} saves the other',
          () async {
        final c = controller();
        await c.sync(SyncTrigger.reconnected);
        fake.named(syncFileName)!.bytes =
            GZipEncoder().encodeBytes(logbook('Theirs'));
        db.updateDive(db.listDives().single.id, {'Comments': 'edited'});
        await c.sync(SyncTrigger.reconnected);
        expect(c.status, SyncStatus.diverged);
        expect(places(), ['Mine']);

        await c.resolve(keepLocal: keepLocal);
        expect(c.status, SyncStatus.synced);
        expect(places(), [keepLocal ? 'Mine' : 'Theirs']);
        final discarded =
            fake.files.singleWhere((f) => isTimestampedBackup(f.name));
        db.close();
        await replaceLogbookFile(path, GZipDecoder().decodeBytes(discarded.bytes));
        db = DivemateDb.open(path);
        expect(places(), [keepLocal ? 'Theirs' : 'Mine']);
      });
    }

    test('a broken file on Drive does not replace the logbook', () async {
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      fake.named(syncFileName)!.bytes = GZipEncoder().encodeBytes([1, 2, 3]);
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.error);
      expect(c.lastError, isNotNull);
      expect(places(), ['Mine']);
    });

    /// Runs [f] when the content of [name] is requested.
    void onDownload(String name, void Function() f) {
      fake.onRequest = (r) async {
        if (r.method == 'GET' &&
            r.url.pathSegments.last == fake.named(name)?.id) {
          f();
        }
      };
    }

    test('an edit made while downloading is not overwritten', () async {
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      fake.named(syncFileName)!.bytes = GZipEncoder().encodeBytes(logbook('Theirs'));
      onDownload(syncFileName,
          () => newDive(db, DateTime(2024, 1, 3, 10), place: 'New'));
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.diverged);
      expect(places(), containsAll(['Mine', 'New']));
    });

    test('a screen opened while downloading is not closed', () async {
      var free = true;
      final c = controller(canAutoReplace: () => free);
      await c.sync(SyncTrigger.reconnected);
      fake.named(syncFileName)!.bytes = GZipEncoder().encodeBytes(logbook('Theirs'));
      onDownload(syncFileName, () => free = false);
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.pendingRemote);
      expect(places(), ['Mine']);
    });

    test('failing to download the documents is not a divergence', () async {
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      fake.named(syncFileName)!.bytes = GZipEncoder().encodeBytes(logbook('Theirs'));
      final zip = ZipEncoder().encode(Archive()..addFile(ArchiveFile('a.jpg', 1, [7])));
      fake.put(documentsBackupName, zip);
      onDownload(documentsBackupName, () => throw const SocketException('down'));
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.offline);
      expect(places(), ['Mine']);

      fake.onRequest = null;
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.synced);
      expect(places(), ['Theirs']);
      expect(File('${tmp.path}/documents/a.jpg').existsSync(), isTrue);
    });

    test('the backup of the documents cannot write outside their folder',
        () async {
      fake.put(documentsBackupName, ZipEncoder().encodeBytes(Archive()
        ..addFile(ArchiveFile.bytes('../../out.jpg', [1]))
        ..addFile(ArchiveFile.bytes('in.jpg', [2]))));
      await svc.syncDocumentsDown();
      expect(File('${tmp.path}/documents/in.jpg').existsSync(), isTrue);
      expect(File('${tmp.path}/../out.jpg').existsSync(), isFalse);
      expect(File('${tmp.path}/documents/out.jpg').existsSync(), isTrue);
    });

    test('the background task says whether it has to be repeated', () async {
      await settings.setAutoBackup(true);
      expect(await runBackgroundTask('pandive.autoBackup', svc), isTrue);
      expect(fake.named(latestBackupName), isNotNull);
      expect(await runBackgroundTask('pandive.syncUpload', svc), isTrue);
      expect(fake.named(syncFileName), isNotNull);
      fake.failure = const SocketException('down');
      expect(await runBackgroundTask('pandive.syncUpload', svc), isFalse);
    });

    test('the images of the documents go up, only when they change', () async {
      var uploads = 0;
      fake.onRequest = (r) async {
        if (r.url.path.startsWith('/upload/') &&
            (r.body.contains(documentsBackupName) ||
                r.url.pathSegments.last ==
                    fake.named(documentsBackupName)?.id)) {
          uploads++;
        }
      };
      List<String> onDrive() => [
            for (final f in ZipDecoder()
                .decodeBytes(fake.named(documentsBackupName)!.bytes))
              f.name,
          ];
      File image(String name) => File('${tmp.path}/documents/$name')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      image('a.jpg');
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.synced);
      expect(onDrive(), ['a.jpg']);

      newDive(db, DateTime(2024, 1, 2, 10));
      await c.sync(SyncTrigger.reconnected);
      expect(uploads, 1);

      image('b.jpg');
      newDive(db, DateTime(2024, 1, 3, 10));
      await c.sync(SyncTrigger.reconnected);
      expect(uploads, 2);
      expect(onDrive(), unorderedEquals(['a.jpg', 'b.jpg']));
    });

    test('offline, signed out and other errors are told apart', () async {
      final c = controller();
      fake.failure = const SocketException('down');
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.offline);
      fake.failure = const DriveNoSession();
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.signedOut);
      expect(c.needsReconnect, isTrue);
      fake.failure = StateError('bug');
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.error);
    });

    test('trouble with who else is connected does not stop the sync', () async {
      fake.put('presence-other.json', utf8.encode('["not a device"]'));
      fake.put('presence-tablet.json', utf8.encode(jsonEncode({
        'device': 'Tablet',
        'time': DateTime.now().toUtc().toIso8601String(),
      })));
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.synced);
      expect(c.otherActive?.device, 'Tablet');

      fake.files.clear();
      fake.onRequest = (r) async {
        if (r.body.contains('presence-')) throw StateError('no');
      };
      final d = controller();
      await d.sync(SyncTrigger.reconnected);
      expect(d.status, SyncStatus.synced);
      expect(d.otherActive, isNull);
    });

    test('Google refusing the session is told from it failing', () async {
      final c = controller();
      fake.refusal = 401;
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.signedOut);
      expect(c.needsReconnect, isTrue);
      for (final status in [403, 500]) {
        fake.refusal = status;
        await c.reconnect(doneText: '');
        expect(c.status, SyncStatus.error, reason: '$status');
      }
      expect(places(), ['Mine']);
    });

    test('with another account, its logbook does not replace this one',
        () async {
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      fake.files.clear();
      fake.put(syncFileName, GZipEncoder().encodeBytes(logbook('Theirs')));
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.diverged);
      expect(places(), ['Mine']);
    });

    test('opening another logbook during an upload leaves it without a base',
        () async {
      final c = controller();
      fake.onRequest = (r) async {
        if (r.url.path.startsWith('/upload/') && r.body.contains(syncFileName)) {
          await detachSync(settings);
        }
      };
      await c.sync(SyncTrigger.reconnected);
      expect(fake.named(syncFileName), isNotNull);
      expect(settings.syncBaseMd5, isNull); // or it would be uploaded over it
    });

    test("resolving when Drive's version is gone uploads this one", () async {
      final c = controller();
      await c.sync(SyncTrigger.reconnected);
      fake.files.removeWhere((f) => f.name == syncFileName);
      await c.resolve(keepLocal: false);
      expect(c.status, SyncStatus.synced);
      expect(fake.named(syncFileName), isNotNull);
      expect(places(), ['Mine']);
    });

    test('turning it on syncs, and off stops it', () async {
      final c = controller();
      await c.setEnabled(false);
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.off);
      expect(fake.files, isEmpty);
      await c.setEnabled(true);
      expect(c.status, SyncStatus.synced);
      expect(fake.named(syncFileName), isNotNull);
    });

    test('on mobile data with "WiFi only" it waits for the user', () async {
      const network = MethodChannel('dev.fluttercommunity.plus/connectivity');
      final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      m.setMockMethodCallHandler(network, (_) async => ['mobile']);
      addTearDown(() => m.setMockMethodCallHandler(network, null));
      await settings.setSyncWifiOnly(true);
      final c = controller();
      await c.sync(SyncTrigger.opened);
      expect(c.status, SyncStatus.manual);
      expect(fake.files, isEmpty);
      await c.sync(SyncTrigger.reconnected);
      expect(c.status, SyncStatus.synced);
    });

    test('a failed reconnection says so', () async {
      final c = controller();
      fake.auth.signInFailure = StateError('no browser');
      await c.reconnect(doneText: '');
      expect(c.status, SyncStatus.error);
      expect(c.lastError, isNotNull);
    });

    test('two triggers at once run a single pass', () async {
      var uploads = 0;
      fake.onRequest = (r) async {
        if (r.url.path.startsWith('/upload/') && r.body.contains(syncFileName)) {
          uploads++;
        }
      };
      final c = controller();
      await Future.wait([c.sync(SyncTrigger.opened), c.sync(SyncTrigger.opened)]);
      expect(uploads, 1);
    });
  });
}
