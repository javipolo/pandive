/// List of Drive backups to restore (latest first). On choosing one,
/// it confirms, downloads it, warns if the current DB has newer changes
/// (last-write stamp) and replaces the content of the active DB.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/db/open/sqlite_open.dart';
import 'package:pandive/core/services/drive/backup_util.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/drive_error_text.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/core/text/relative_date.dart';
import 'package:pandive/l10n/app_localizations.dart';

class RestoreList extends StatefulWidget {
  final DriveBackupService svc;
  final Settings settings;
  final Future<void> Function(List<int> bytes) onReplaceContent;
  const RestoreList({
    super.key,
    required this.svc,
    required this.settings,
    required this.onReplaceContent,
  });

  @override
  State<RestoreList> createState() => _RestoreListState();
}

class _RestoreListState extends State<RestoreList> {
  late final Future<List<BackupEntry>> _future = widget.svc.listBackups();

  Future<void> _restore(BackupEntry e) async {
    final t = AppLocalizations.of(context);
    // The app's messenger: this screen is gone when the restore ends.
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmDialog(context, t.restoreConfirm(e.name),
        confirmLabel: t.restore)) {
      return;
    }
    if (!mounted) return;
    try {
      final bytes = await withProgress(
          context, t.working, () => widget.svc.downloadBackup(e.id));
      if (!mounted || !await _confirmIfOlder(bytes) || !mounted) return;
      // Everything that needs the network goes first: if it fails, the current
      // logbook hasn't been touched.
      await withProgress(context, t.working, widget.svc.syncDocumentsDown);
      await widget.onReplaceContent(bytes); // goes back to the main screen
      messenger.showSnackBar(SnackBar(content: Text(t.restoreDone)));
    } catch (err) {
      messenger.showSnackBar(SnackBar(content: Text(driveErrorText(t, err))));
    }
  }

  /// Failsafe: if the current DB has writes newer than the backup,
  /// warns with both dates before overwriting it. true = continue.
  /// Throws [InvalidLogbook] if the backup isn't a logbook.
  Future<bool> _confirmIfOlder(List<int> backup) async {
    final tmp = tempDbPath(
        'pandive-restore-${DateTime.now().millisecondsSinceEpoch}.ddb');
    final DateTime? remote;
    try {
      await writeDbFile(tmp, backup);
      checkLogbookFile(tmp);
      remote = lastWriteUtcOf(tmp);
    } finally {
      await deleteDbFile(tmp);
    }
    final dbPath = widget.settings.dbPath;
    final local = dbPath == null ? null : lastWriteUtcOf(dbPath);
    if (!restoreWouldLoseData(local, remote) || !mounted) return true;
    final t = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    String fmt(DateTime d) => relativeDateTime(d.toLocal(), t, locale);
    return confirmDialog(
      context,
      t.restoreOlderWarning(
          fmt(local!), remote == null ? t.unknownDate : fmt(remote)),
      confirmLabel: t.restoreAnyway,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    return Scaffold(
      appBar: AppBar(title: Text(t.restore)),
      body: FutureBuilder<List<BackupEntry>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(driveErrorText(t, snap.error!),
                    textAlign: TextAlign.center),
              ),
            );
          }
          final items = snap.data ?? const <BackupEntry>[];
          if (items.isEmpty) {
            return Center(child: Text(t.noResults));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final e = items[i];
              return ListTile(
                leading: Icon(e.isLatest ? Icons.star : Icons.history),
                title: Text(e.isLatest ? t.latest : e.name),
                subtitle: e.modified == null
                    ? null
                    : Text(relativeDateTime(e.modified!.toLocal(), t, locale)),
                onTap: () => _restore(e),
              );
            },
          );
        },
      ),
    );
  }
}
