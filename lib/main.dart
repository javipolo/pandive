import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/app.dart';
import 'core/db/open/sqlite_open.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';
import 'package:pandive/core/services/drive/unload_guard.dart';
import 'package:pandive/core/services/drive/web_oauth.dart';
import 'package:pandive/core/services/drive/backup_worker.dart';
import 'package:pandive/core/services/drive/drive_web_session.dart';
import 'core/platform.dart';
import 'core/settings/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting(); // all locales (es + en)
  await initSqlite(); // web: loads sqlite3.wasm (no-op on native)
  initWebOAuth(); // web: preload Google sign-in (popup on click)
  if (isWeb) await DriveWebSession.restore(); // remembered account
  installUnloadGuard(() => syncController.hasUnsyncedChanges); // web
  await initBackupWorker(); // automatic background backup (WorkManager)
  final settings = await Settings.load();
  runApp(PandiveApp(settings: settings));
}
