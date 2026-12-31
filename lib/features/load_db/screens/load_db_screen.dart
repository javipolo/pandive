/// Initial screen when no database is loaded: lets you pick a
/// DiveMate .ddb file (the app works on its own copy, see
/// `load_db_files.dart`), create an empty one or import a .ssrf.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/db/open/sqlite_open.dart';
import 'package:pandive/core/import/subsurface_import.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/drive_error_text.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/storage/logbook_path.dart';
import 'package:pandive/core/widgets/dialogs/import_progress.dart';
import 'package:pandive/features/load_db/logic/load_db_files.dart';
import 'package:pandive/core/services/drive/sync_upload.dart';
import 'package:pandive/features/load_db/logic/open_from_drive.dart';
import 'package:pandive/features/load_db/widgets/load_db_buttons.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Error opening the active DB, to show it localised on the screen.
enum DbLoadError { invalid, openFailed }

class LoadDbScreen extends StatefulWidget {
  final Settings settings;
  final DbLoadError? error;
  final String? errorDetail; // detail for openFailed
  final Future<void> Function(String path) onLoaded;

  const LoadDbScreen({
    super.key,
    required this.settings,
    required this.error,
    this.errorDetail,
    required this.onLoaded,
  });
  @override
  State<LoadDbScreen> createState() => _LoadDbScreenState();
}

class _LoadDbScreenState extends State<LoadDbScreen> {
  bool _busy = false;
  String? _localError;

  // Runs [action] with the busy flag and catches localised errors.
  Future<void> _run(
      Future<void> Function() action, String Function(Object) err) async {
    setState(() {
      _busy = true;
      _localError = null;
    });
    try {
      await action();
    } catch (e, stack) {
      debugPrint('Opening a logbook: $e\n$stack');
      if (mounted) setState(() => (_busy = false, _localError = err(e)));
    }
  }

  // A logbook from a file or a new one isn't Drive's: sync off, or it would be
  // uploaded over the one there.
  Future<void> _loaded(String path) async {
    await detachSync(widget.settings);
    await widget.onLoaded(path);
  }

  void _pick() => _run(() async {
        final dest = await pickDdbCopy();
        if (dest == null) return setState(() => _busy = false);
        await _loaded(dest);
      }, (e) => e is InvalidLogbook
          ? AppLocalizations.of(context).invalidDb
          : AppLocalizations.of(context).errorLoad('$e'));

  void _createNew() => _run(() async {
        final dest = await newDbPath();
        await deleteDbFile(dest); // web: the logbook it replaces
        DivemateDb.createEmpty(dest).close();
        await _loaded(dest);
      }, (e) => AppLocalizations.of(context).errorCreate('$e'));

  // The newest logbook on Google Drive (synced or latest backup).
  void _fromDrive() => _run(() async {
        final t = AppLocalizations.of(context);
        final String? path;
        try {
          path = await openFromDrive(context, widget.settings);
        } on DriveSignInCancelled {
          if (mounted) setState(() => _busy = false);
          return;
        }
        if (!mounted) return;
        if (path == null) {
          return setState(() => (_busy = false, _localError = t.driveNoLogbook));
        }
        await widget.onLoaded(path);
      }, (e) => driveErrorText(AppLocalizations.of(context), e));

  // Imports a .ssrf creating a new logbook and dumping it into it.
  void _importSsrf() => _run(() async {
        final xml = await pickTextFile();
        if (xml == null) return setState(() => _busy = false);
        final file = openDiveXml(xml);
        if (!mounted) return;
        if (file.isEmpty) {
          return setState(() => (
                _busy = false,
                _localError = AppLocalizations.of(context).nothingToImport
              ));
        }
        final dest = await newDbPath();
        await deleteDbFile(dest); // web: the logbook it replaces
        final db = DivemateDb.createEmpty(dest);
        try {
          if (!mounted) return;
          await withProgressBar(
              context, AppLocalizations.of(context).importing, (p) => file.importInto(db, onProgress: p));
        } finally {
          db.close();
        }
        await _loaded(dest);
      }, (e) => AppLocalizations.of(context).errorCreate('$e'));

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final err = _localError ??
        switch (widget.error) {
          DbLoadError.invalid => t.invalidDb,
          DbLoadError.openFailed => t.dbOpenFailed(widget.errorDetail ?? ''),
          null => null,
        };
    return Scaffold(
      appBar: AppBar(title: const Text('PanDive')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Image.asset('assets/logo/pandive_splash.png',
                    width: 128, height: 128),
              ),
              const SizedBox(height: 16),
              Text(
                t.loadHeadline,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                t.loadSubtitle,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (err != null) ...[
                Text(
                  err,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
              ],
              LoadDbButtons(
                busy: _busy,
                onPick: _pick,
                onCreate: _createNew,
                onImport: _importSsrf,
                onDrive: DriveBackupService().available ? _fromDrive : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
