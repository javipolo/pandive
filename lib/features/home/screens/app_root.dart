/// AppRoot: picks the initial screen. With a valid DB, the app; otherwise it
/// creates an empty one automatically (first launch) or shows the load
/// screen (on Change database or after an error).
library;

import 'package:material_ui/material_ui.dart';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/db/open/sqlite_open.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/drive/backup_worker.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';
import 'package:pandive/core/services/drive/sync_upload.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/storage/logbook_path.dart';
import 'package:pandive/features/home/screens/home_screen.dart';
import 'package:pandive/features/load_db/screens/load_db_screen.dart';

class AppRoot extends StatefulWidget {
  final Settings settings;
  const AppRoot({super.key, required this.settings});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  DivemateDb? _db;
  DbLoadError? _error;
  String? _errorDetail;
  bool _forceLoad = false; // true = show the load screen (Change DB)

  @override
  void initState() {
    super.initState();
    // Web: reopen the logbook kept in the browser; if there's none (first
    // visit, site data cleared) start on the load screen, not an empty one.
    final path = widget.settings.dbPath;
    if (isWeb && (path == null || !dbFileExists(path))) {
      _forceLoad = true;
      _tryOpen(null);
      return;
    }
    _tryOpen(path);
  }

  void _tryOpen(String? path) {
    _db?.close();
    _db = null;
    _error = null;
    _errorDetail = null;
    if (path == null) {
      // First launch without DB: create an empty one automatically. If the user
      // chose "Change database" (_forceLoad), show the screen.
      if (_forceLoad) {
        setState(() {});
      } else {
        _autoCreate();
      }
      return;
    }
    try {
      _db = DivemateDb.open(path);
      if (!isWeb) _maybeBackup(); // no Drive backup on web
      _startSync();
    } on InvalidLogbook {
      _error = DbLoadError.invalid;
    } catch (e, stack) {
      debugPrint('Opening the logbook: $e\n$stack');
      _error = DbLoadError.openFailed;
      _errorDetail = '$e';
    }
    setState(() {});
  }

  // Creates an empty logbook in the app documents and opens it.
  Future<void> _autoCreate() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dest = '${docs.path}/logbook.ddb';
      DivemateDb.createEmpty(dest).close();
      await widget.settings.setDbPath(dest);
      if (mounted) _tryOpen(dest);
    } catch (e, stack) {
      debugPrint('Creating the logbook: $e\n$stack');
      _error = DbLoadError.openFailed;
      _errorDetail = '$e';
      _forceLoad = true; // fall back to the manual load screen
      if (mounted) setState(() {});
    }
  }

  // Drive backup: immediate copy on startup (silent) and, if automatic
  // backup is on, (re)schedules the periodic background task.
  Future<void> _maybeBackup() async {
    final s = widget.settings;
    try {
      if (s.autoBackup) await registerAutoBackup(wifiOnly: s.backupWifiOnly);
      await DriveBackupService().backupIfNeeded(s);
    } catch (e) {
      // Not asked for by the user, and retried on the next start or by the
      // periodic task: e.g. opening the app with no network isn't an error.
      debugPrint('Startup backup: $e');
    }
  }

  // Cross-device sync: attach the controller to this DB and sync
  // (also after reload/restore: a local change gets uploaded).
  void _startSync() {
    syncController.attach(SyncHost(
      settings: widget.settings,
      db: () => _db,
      replace: _replaceContent,
      canAutoReplace: () => mounted && !Navigator.of(context).canPop(),
    ));
    Future.microtask(() => syncController.sync(SyncTrigger.opened));
  }

  // Replaces the content of the active DB with [bytes], downloaded from Drive
  // (sync or restore): close, write, reopen. Goes back to the main screen: open
  // ones use the old DB. On failure the old logbook is reopened, and it throws.
  Future<void> _replaceContent(List<int> bytes) async {
    final path = widget.settings.dbPath;
    if (path == null) return;
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    _db?.close();
    _db = null;
    try {
      await replaceLogbookFile(path, bytes);
    } finally {
      if (mounted) _tryOpen(path);
    }
  }

  @override
  void dispose() {
    syncController.detach();
    _db?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final db = _db;
    if (db == null) {
      // While the DB is created automatically (no error and no Change DB).
      if (_error == null && !_forceLoad) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return LoadDbScreen(
        settings: widget.settings,
        error: _error,
        errorDetail: _errorDetail,
        onLoaded: (path) async {
          await widget.settings.setDbPath(path);
          _forceLoad = false;
          _tryOpen(path);
        },
      );
    }
    return HomeScreen(
      key: ValueKey(db), // new DB (reload/restore) -> rebuild tabs
      db: db,
      settings: widget.settings,
      onChangeDb: () async {
        await widget.settings.setDbPath(null);
        _forceLoad = true;
        _tryOpen(null);
      },
      onReplaceContent: _replaceContent,
      onReplaceDb: _replaceDb,
    );
  }

  // Replaces the active DB with the .ddb at [src] (copy to documents and open).
  Future<void> _replaceDb(String src) async {
    final dest = await newDbPath();
    await File(src).copy(dest);
    await widget.settings.setDbPath(dest);
    await forgetSyncBase(widget.settings);
    _tryOpen(dest);
  }
}
