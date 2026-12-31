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
    show DrivePermissionMissing, DriveSignInCancelled;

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
  static final DriveBackupService _shared = DriveBackupService._(platformDriveAuth());
  factory DriveBackupService() => _shared;
  DriveBackupService._(this._auth) : _http = http.Client();

  /// With another session and another internet.
  @visibleForTesting
  DriveBackupService.withAuth(this._auth, this._http);

  final DriveAuth _auth;
  final http.Client _http;

  static const _folderName = 'Pandive Backups';

  String? _folderId;

  String? get email => _auth.email;
  bool get connected => _auth.connected;

  /// See [DriveAuth.needsSignIn].
  ValueListenable<bool> get needsSignIn => _auth.needsSignIn;

  /// Can this service reach a Drive at all? Not if the app was built without
  /// this platform's client ID.
  bool get available => _auth.configured;

  /// See [DriveAuth.prepare]: once, at startup.
  Future<void> prepare() => _auth.prepare();

  /// See [DriveAuth.signIn].
  Future<void> signIn({required String doneText}) async {
    _folderId = null; // may be another account's
    await _auth.signIn(doneText: doneText);
  }

  Future<void> signOut() async {
    _folderId = null;
    await _auth.signOut();
  }

  /// Silent reconnection (no UI), also in the background isolate: true if there
  /// is a session.
  Future<bool> signInSilently() => _auth.restore();

  /// Authenticated Drive client, or [DriveNoSession]: only [signIn] asks the
  /// user for one.
  Future<drive.DriveApi> _api() async {
    final token = await _auth.accessToken();
    if (token == null) throw const DriveNoSession();
    return drive.DriveApi(_BearerClient(_http, token, _auth.tokenRefused));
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

/// http.Client that adds the bearer token to each request (for googleapis)
/// and tells when Google refuses it.
class _BearerClient extends http.BaseClient {
  final http.Client _inner;
  final String _token;
  final void Function() _onRefused;
  _BearerClient(this._inner, this._token, this._onRefused);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    request.headers['Authorization'] = 'Bearer $_token';
    final res = await _inner.send(request);
    if (res.statusCode == 401) _onRefused();
    return res;
  }
}
