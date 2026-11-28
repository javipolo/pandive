/// Start from Google Drive (load screen, every platform): the synced logbook
/// or the latest backup, whichever is newer. On web it is kept in IndexedDB.
/// Logbooks opened from a file start with sync off, so a stale base from an
/// earlier visit can't overwrite Drive.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/db/open/sqlite_open.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/drive_backup.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/progress_dialog.dart';
import 'package:pandive/features/load_db/logic/load_db_files.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Signs in (web: popup, so call it from the button) and downloads the most
/// recent logbook on Drive: the synced one or the latest backup. From the
/// sync file it becomes the sync base (sync on), so edits go back to Drive.
/// Returns its path, or null if Drive has neither. Throws
/// [DriveSignInCancelled] if the user closed the Google sign-in.
Future<String?> openFromDrive(BuildContext context, Settings s) async {
  final t = AppLocalizations.of(context);
  final svc = DriveBackupService();
  if (!svc.connected) await svc.signIn(browserDoneText: t.oauthBrowserDone);
  if (!svc.connected) throw const DriveSignInCancelled();
  if (!context.mounted) return null;
  return withProgress(context, t.driveDownloading, () async {
    final remote = await svc.remoteSync();
    if (remote == null) throw StateError(t.driveUnreachable);
    final backups = await svc.listBackups();
    final backup = backups.isEmpty ? null : backups.first; // latest first
    final useSync = remote.exists &&
        (backup == null ||
            !(backup.modified ?? DateTime(0))
                .isAfter(remote.modified ?? DateTime(0)));
    if (!useSync && backup == null) return null;
    final bytes = useSync
        ? await svc.downloadSync(remote)
        : await svc.downloadBackupBytes(backup!.id);
    if (bytes == null) throw StateError(t.driveUnreachable);
    final path = isWeb ? webDbPath : await newDbPath();
    await writeDbFile(path, bytes);
    await svc.syncDocumentsDown(); // document images (native only)
    if (!useSync) {
      await detachWebSync(s);
      return path;
    }
    // Base stamp = that of the opened DB (opening may fill in columns).
    final db = DivemateDb.open(path);
    final stamp = db.lastWriteRaw;
    db.close();
    await s.setSyncBase(remote.md5, stamp);
    await s.setSyncEnabled(true);
    return path;
  });
}

/// A logbook not from the sync file: sync off and no base (turning sync on
/// later asks what to keep instead of overwriting either side).
Future<void> detachWebSync(Settings s) async {
  await s.setSyncEnabled(false);
  await s.setSyncBase(null, null);
}

/// The user closed the Google sign-in: nothing to report.
class DriveSignInCancelled implements Exception {
  const DriveSignInCancelled();
}
