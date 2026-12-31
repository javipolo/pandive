// When the sync starts by itself: after a while without writing, on leaving the
// app and on coming back.
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';

import '../support/fake_drive.dart';
import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';
import '../support/wait_for.dart';

void main() {
  late DivemateDb db;
  late FakeDrive fake;
  late SyncController sync;
  late int uploads;
  List<int>? replacedBy;

  /// Already in sync with Drive.
  Future<void> start(WidgetTester tester) async {
    final dir = Directory.systemTemp.createTempSync('pandive_triggers');
    addTearDown(() => dir.deleteSync(recursive: true));
    useAppDir(dir);
    db = tempLogbook();
    newDive(db, DateTime(2024, 1, 1, 10));
    fake = FakeDrive();
    replacedBy = null;
    final settings =
        (await tester.runAsync(() => testSettings({'sync_enabled': true})))!;
    sync = SyncController(DriveBackupService.withApi(fake.api));
    sync.attach(SyncHost(
      settings: settings,
      db: () => db,
      replace: (bytes) async => replacedBy = bytes,
      canAutoReplace: () => true,
    ));
    await tester.runAsync(() => sync.sync(SyncTrigger.reconnected));
    expect(sync.status, SyncStatus.synced);
    uploads = 0;
    fake.onRequest = (r) async {
      if (r.url.path.startsWith('/upload/') &&
          r.url.pathSegments.last == fake.named(syncFileName)?.id) {
        uploads++;
      }
    };
  }

  Future<void> ticks(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(seconds: 20));
    }
  }

  testWidgets('uploads after two minutes without writing, not before',
      (tester) async {
    await start(tester);
    newDive(db, DateTime(2024, 1, 2, 10));
    await ticks(tester, 5);
    newDive(db, DateTime(2024, 1, 3, 10)); // still at it: starts over
    await ticks(tester, 6);
    expect(sync.status, SyncStatus.synced);
    expect(uploads, 0);
    await ticks(tester, 1);
    await waitUntil(tester, () => uploads == 1 && !sync.hasUnsyncedChanges);
    sync.detach();
  }, variant: onLinux);

  testWidgets('leaving the app uploads what is pending', (tester) async {
    await start(tester);
    newDive(db, DateTime(2024, 1, 2, 10));
    sync.didChangeAppLifecycleState(AppLifecycleState.paused);
    await waitUntil(tester, () => uploads == 1 && !sync.hasUnsyncedChanges);
    sync.detach();
  }, variant: onLinux);

  testWidgets('coming back brings the changes of the other device',
      (tester) async {
    await start(tester);
    fake.named(syncFileName)!.bytes = GZipEncoder().encodeBytes([1, 2, 3]);
    sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await ticks(tester, 1);
    expect(replacedBy, isNull); // synced a moment ago
    sync.lastSync = DateTime.now().subtract(const Duration(minutes: 1));
    sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await waitUntil(tester, () => replacedBy != null);
    expect(replacedBy, [1, 2, 3]);
    sync.detach();
  }, variant: onLinux);
}
