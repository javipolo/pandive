/// Text for the user of an exception thrown by a Drive operation.
library;

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'drive_backup.dart';
import 'network.dart';

String driveErrorText(AppLocalizations t, Object e) => switch (e) {
      DriveNoSession() => t.driveSignedOut,
      InvalidLogbook() => t.invalidDb,
      _ when isOfflineError(e) => t.driveUnreachable,
      _ => t.driveError('$e'),
    };
