/// Google sign-in for Drive. How a session starts and lasts depends on the
/// platform (each has its own implementation, see `platform_drive_auth.dart`);
/// the rest of the app only sees [DriveAuth].
library;

import 'package:flutter/foundation.dart';
import 'package:googleapis/drive/v3.dart' as drive;

/// drive.file: only the files the app itself created.
const driveFileScope = drive.DriveApi.driveFileScope;
const driveScopes = [driveFileScope, 'email', 'openid'];

/// The user closed or refused the Google sign-in: nothing to report.
class DriveSignInCancelled implements Exception {
  const DriveSignInCancelled();
  @override
  String toString() => 'Google sign-in cancelled';
}

/// The user signed in but left out the access to Drive: Google asks for each
/// permission with a box of its own.
class DrivePermissionMissing implements Exception {
  const DrivePermissionMissing();
  @override
  String toString() => 'Google Drive permission not granted';
}

abstract interface class DriveAuth {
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
  /// close or refuse it, [DrivePermissionMissing] if they don't let the app use
  /// Drive. [doneText]: what the browser tab says at the end
  /// (desktop only).
  Future<void> signIn({required String doneText});

  /// Forgets the session of this device only. The access isn't revoked at
  /// Google: that covers the whole project, so it could disconnect the user's
  /// other devices too.
  Future<void> signOut();

  /// Access token valid for a couple of minutes at least, renewed if possible
  /// without the user; null if there's no session.
  Future<String?> accessToken();

  /// Google refused the last [accessToken] before its time: it isn't given
  /// again.
  void tokenRefused();
}
