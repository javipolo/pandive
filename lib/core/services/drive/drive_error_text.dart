/// Text for the user of an exception thrown by a Drive operation.
library;

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/network.dart';

String driveErrorText(AppLocalizations t, Object e) => switch (e) {
      DriveSignInCancelled() => t.driveSignedOut,
      DrivePermissionMissing() => t.driveNoPermission,
      _ when isSessionError(e) => t.driveSignedOut,
      InvalidLogbook() => t.invalidDb,
      _ when isOfflineError(e) => t.driveUnreachable,
      _ => t.driveError('$e'),
    };
