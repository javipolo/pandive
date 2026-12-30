/// Sync upload shared by the app ([SyncController]) and the background worker
/// (WorkManager isolate, no UI).
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/snapshot.dart';
import 'package:pandive/core/services/drive/sync_logic.dart';

/// What this device and Drive look like now, for [decideSync].
SyncObservation observeSync(Settings s, DivemateDb db, RemoteSync remote) =>
    SyncObservation(
      baseMd5: s.syncBaseMd5,
      baseStamp: s.syncBaseStamp,
      localStamp: db.lastWriteRaw,
      localEmpty: db.listDives().isEmpty,
      remoteExists: remote.exists,
      remoteMd5: remote.md5,
    );

/// Uploads [db] as the sync file and makes it the new base.
Future<void> uploadSnapshot(DriveBackupService svc, Settings s, DivemateDb db,
    RemoteSync remote) async {
  final (bytes, stamp) = await snapshotBytes(db);
  final md5 = await svc.uploadSync(bytes, remote);
  await s.setSyncBase(md5, stamp);
  await saveBaseCopy(bytes);
  await svc.syncDocumentsUp(s);
}

/// Copy of the base version (the three-way merge, layer 2, will need it).
Future<void> saveBaseCopy(List<int> bytes) async {
  if (isWeb) return; // in-memory only there: nothing to keep
  final dir = await getApplicationSupportDirectory();
  await File('${dir.path}/sync-base.ddb').writeAsBytes(bytes, flush: true);
}

/// Upload from WorkManager (app frozen or closed): opens the DB read-only
/// and uploads only if the only change is local. Never downloads or resolves
/// divergences (that needs the UI). Throws on failure (WorkManager retries).
Future<void> syncUploadInBackground(Settings s,
    [DriveBackupService? drive]) async {
  final path = s.dbPath;
  if (!s.syncEnabled || path == null) return;
  final svc = drive ?? DriveBackupService();
  final remote = await svc.remoteSync();
  final db = DivemateDb.open(path, readOnly: true);
  try {
    if (decideSync(observeSync(s, db, remote)) == SyncAction.upload) {
      await uploadSnapshot(svc, s, db, remote);
    }
  } finally {
    db.close();
  }
}
