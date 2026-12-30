/// DB backup/restore on Google Drive (visible folder "Pandive
/// Backups", scope drive.file), and the files of the sync between devices.
/// Signing in is [DriveAuth]'s; the operations are in the `part`s.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart'
    show ValueListenable, visibleForTesting;
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/storage/documents_storage.dart';
import 'package:pandive/core/services/drive/backup_util.dart';
import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/platform_drive_auth.dart';
import 'package:pandive/core/services/drive/network.dart';
import 'package:pandive/core/services/drive/snapshot.dart';

export 'package:pandive/core/services/drive/auth/drive_auth.dart'
    show DriveSignInCancelled;

part 'drive_backup_ops.dart';
part 'drive_sync_ops.dart';

/// A backup listed on Drive (to restore).
class BackupEntry {
  final String id;
  final String name;
  final DateTime? modified;
  final bool isLatest;
  const BackupEntry(this.id, this.name, this.modified, this.isLatest);
}

/// There is no usable Google session: never connected, signed out, or access
/// revoked/expired. The user has to connect the account again.
class DriveNoSession implements Exception {
  const DriveNoSession();
  @override
  String toString() => 'Not connected to Google Drive';
}

/// Did [e] happen because there's no session, or because Google refused the one
/// there was? The user has to connect again.
bool isSessionError(Object e) =>
    e is DriveNoSession ||
    (e is drive.DetailedApiRequestError && e.status == 401);

/// The app has one Google session, so every `DriveBackupService()` is the same
/// object: signing out or switching account reaches sync and backups alike.
///
/// Operations return their result or throw: [DriveNoSession] without a session,
/// the network/API exception otherwise. Never null/false for a failure.
class DriveBackupService {
  static final DriveBackupService _shared = DriveBackupService._(null);
  factory DriveBackupService() => _shared;
  DriveBackupService._(this._fixedApi);

  /// Talks to [api] with no sign-in (tests: a fake Drive over HTTP).
  @visibleForTesting
  DriveBackupService.withApi(drive.DriveApi api) : this._(api);

  final drive.DriveApi? _fixedApi;

  static const _folderName = 'Pandive Backups';

  final _auth = platformDriveAuth();
  String? _folderId;

  String? get email => _auth.email;
  bool get connected => _fixedApi != null || _auth.connected;

  /// See [DriveAuth.needsSignIn].
  ValueListenable<bool> get needsSignIn => _auth.needsSignIn;

  /// Can this service reach a Drive at all? Not if the app was built without
  /// this platform's client ID.
  bool get available => _fixedApi != null || _auth.configured;

  /// See [DriveAuth.prepare]: once, at startup.
  Future<void> prepare() => _auth.prepare();

  /// See [DriveAuth.signIn].
  Future<void> signIn({String browserDoneText = ''}) async {
    _folderId = null; // may be another account's
    await _auth.signIn(doneText: browserDoneText);
  }

  Future<void> signOut() async {
    _folderId = null;
    await _auth.signOut();
  }

  /// Silent reconnection (no UI), also in the background isolate: true if there
  /// is a session.
  Future<bool> signInSilently() async => _fixedApi != null || await _auth.restore();

  /// Authenticated Drive client. Without a session: starts the consent if
  /// [interactive], and throws [DriveNoSession] if there's still none.
  Future<drive.DriveApi> _api({bool interactive = false}) async {
    if (_fixedApi != null) return _fixedApi;
    var token = await _auth.accessToken();
    if (token == null && interactive) {
      await signIn();
      token = await _auth.accessToken();
    }
    if (token == null) throw const DriveNoSession();
    return drive.DriveApi(_BearerClient(token));
  }

  Future<String> _ensureFolder(drive.DriveApi api) async {
    if (_folderId != null) return _folderId!;
    final res = await api.files.list(
      q: "mimeType='application/vnd.google-apps.folder' and "
          "name='$_folderName' and trashed=false",
      $fields: 'files(id)',
    );
    final found = res.files;
    if (found != null && found.isNotEmpty) return _folderId = found.first.id!;
    final created = await api.files.create(drive.File()
      ..name = _folderName
      ..mimeType = 'application/vnd.google-apps.folder');
    return _folderId = created.id!;
  }

  Future<String?> dbHash(String? path) async {
    if (path == null) return null;
    final f = File(path);
    if (!f.existsSync()) return null;
    return sha256.convert(await f.readAsBytes()).toString();
  }
}

/// http.Client that adds the bearer token to each request (for googleapis).
class _BearerClient extends http.BaseClient {
  final http.Client _inner = http.Client();
  final String _token;
  _BearerClient(this._token);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_token';
    return _inner.send(request);
  }
}
