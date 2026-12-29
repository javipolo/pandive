/// Which Google session each platform uses.
library;

import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/drive/auth/app_auth_grants.dart';
import 'package:pandive/core/services/drive/auth/desktop_oauth.dart';
import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/stored_drive_auth.dart';
import 'package:pandive/core/services/drive/auth/web_drive_auth.dart';

DriveAuth platformDriveAuth() => isWeb
    ? WebDriveAuth()
    : StoredDriveAuth(isLinux ? const DesktopOAuth() : const AppAuthGrants());
