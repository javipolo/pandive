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
///
/// A base from another file (the user switched Google accounts) is no base: the
/// two logbooks have nothing to do with each other.
SyncObservation observeSync(Settings s, DivemateDb db, RemoteSync remote) =>
    SyncObservation(
      baseMd5: s.syncBaseFileId == null || s.syncBaseFileId == remote.id
          ? s.syncBaseMd5
          : null,
      baseStamp: s.syncBaseStamp,
      localStamp: db.lastWriteRaw,
      localEmpty: db.listDives().isEmpty,
      remoteExists: remote.exists,
      remoteMd5: remote.md5,
    );

/// Uploads [db] as the sync file and makes it the new base, unless meanwhile
/// another logbook was opened or sync turned off (the base is no longer ours).
Future<void> uploadSnapshot(DriveBackupService svc, Settings s, DivemateDb db,
    RemoteSync remote) async {
  final (bytes, stamp) = await snapshotBytes(db);
  final base = (s.syncBaseMd5, s.syncBaseStamp);
  final uploaded = await svc.uploadSync(bytes, remote);
  if (!s.syncEnabled || (s.syncBaseMd5, s.syncBaseStamp) != base) return;
  await s.setSyncBase(uploaded.md5, stamp, fileId: uploaded.id);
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
  if (!await svc.signInSilently()) return; // retrying wouldn't help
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
