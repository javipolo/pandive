/// The sync base (what this device and Drive last had in common) and the upload,
/// shared by the app ([SyncController]) and the background worker (WorkManager
/// isolate, no UI).
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/snapshot.dart';
import 'package:pandive/core/services/drive/sync_logic.dart';

/// What this device and Drive look like now, for [decideSync].
///
/// A base from another file (the user switched Google accounts) is no base: the
/// two logbooks have nothing to do with each other.
SyncObservation observeSync(Settings s, DivemateDb db, RemoteSync? remote) =>
    SyncObservation(
      baseMd5: s.syncBaseFileId == null || s.syncBaseFileId == remote?.id
          ? s.syncBaseMd5
          : null,
      baseStamp: s.syncBaseStamp,
      localStamp: db.lastWriteRaw,
      localEmpty: db.listDives().isEmpty,
      remoteExists: remote != null,
      remoteMd5: remote?.md5,
    );

/// Uploads [db] as the sync file and makes it the new base, unless meanwhile
/// another logbook was opened or sync turned off (the base is no longer ours).
Future<void> uploadSnapshot(DriveBackupService svc, Settings s, DivemateDb db,
    RemoteSync? remote) async {
  final (bytes, stamp) = await snapshotBytes(db);
  final base = (s.syncBaseMd5, s.syncBaseStamp);
  final uploaded = await svc.uploadSync(bytes, remote);
  if (!s.syncEnabled || (s.syncBaseMd5, s.syncBaseStamp) != base) return;
  await s.setSyncBase(uploaded.md5, stamp, fileId: uploaded.id);
  await saveBaseCopy(bytes);
  await svc.syncDocumentsUp(s);
}

/// The logbook of this device is now another one, not from the sync file: no
/// base, so with sync on it asks which to keep instead of overwriting either.
Future<void> forgetSyncBase(Settings s) => s.setSyncBase(null, null);

/// Like [forgetSyncBase], and sync off: the user starts from another logbook.
Future<void> detachSync(Settings s) async {
  await s.setSyncEnabled(false);
  await forgetSyncBase(s);
}

/// Copy of the base version, for the three-way merge of layer 2
/// (docs/sync-plan.md): kept from now on so that it exists by then.
Future<void> saveBaseCopy(List<int> bytes) async {
  if (isWeb) return; // no files on disk there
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
