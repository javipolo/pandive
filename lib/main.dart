import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:pandive/app.dart';
import 'package:pandive/core/db/open/sqlite_open.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';
import 'package:pandive/core/services/drive/unload_guard.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/backup_worker.dart';
import 'package:pandive/core/settings/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting(); // all locales (es + en)
  await initSqlite(); // web: loads sqlite3.wasm (no-op on native)
  await DriveBackupService().prepare();
  installUnloadGuard(() => syncController.hasUnsyncedChanges); // web
  await initBackupWorker(); // automatic background backup (WorkManager)
  final settings = await Settings.load();
  runApp(PandiveApp(settings: settings));
}
