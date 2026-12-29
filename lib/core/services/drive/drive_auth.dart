/// Google sign-in for Drive. How a session starts and lasts depends on the
/// platform (each has its own implementation, see [DriveAuth.forPlatform]);
/// the rest of the app only sees [DriveAuth].
library;

import 'package:flutter/foundation.dart';
import 'package:googleapis/drive/v3.dart' as drive;

import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/drive/app_auth_grants.dart';
import 'package:pandive/core/services/drive/desktop_oauth.dart';
import 'package:pandive/core/services/drive/stored_drive_auth.dart';
import 'package:pandive/core/services/drive/web_drive_auth.dart';

/// drive.file: only the files the app itself created.
const driveScopes = [drive.DriveApi.driveFileScope, 'email', 'openid'];

/// The user closed or refused the Google sign-in: nothing to report.
class DriveSignInCancelled implements Exception {
  const DriveSignInCancelled();
  @override
  String toString() => 'Google sign-in cancelled';
}

abstract interface class DriveAuth {
  factory DriveAuth.forPlatform() => isWeb
      ? WebDriveAuth()
      : StoredDriveAuth(
          isLinux ? const DesktopOAuth() : const AppAuthGrants());

  /// Was the app built with this platform's client ID? Without it there's no
  /// sign-in.
  bool get configured;

  /// Account connected, or the last one if the session expired.
  String? get email;

  bool get connected;

  /// True when only the user can get a session, by signing in: there is none,
  /// it expired or Google stopped accepting it.
  ValueListenable<bool> get needsSignIn;

  /// At startup, so that a later [signIn] can open straight from the tap.
  Future<void> prepare();

  /// Picks up the session of an earlier run, without UI. Is there one?
  Future<bool> restore();

  /// Asks the user, in Google's page. Throws [DriveSignInCancelled] if they
  /// close or refuse it. [doneText]: what the browser tab says at the end
  /// (desktop only).
  Future<void> signIn({String doneText = ''});

  Future<void> signOut();

  /// Access token valid for a couple of minutes at least, renewed if possible
  /// without the user; null if there's no session.
  Future<String?> accessToken();
}
