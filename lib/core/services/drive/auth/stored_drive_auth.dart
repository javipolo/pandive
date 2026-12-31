/// Drive session that lasts between runs (Android, Linux): the refresh token is
/// kept in the system's secure storage and gives access tokens without asking
/// the user again, also from the background backup.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';

const _kRefresh = 'drive_refresh_token';
const _kEmail = 'drive_email';

class StoredDriveAuth implements DriveAuth {
  StoredDriveAuth(this._grants);

  final OAuthGrants _grants;
  final _storage = const FlutterSecureStorage();
  String? _refreshToken;
  OAuthTokens? _tokens; // the last ones; their access lasts ~1 h

  @override
  String? email;

  @override
  final ValueNotifier<bool> needsSignIn = ValueNotifier(false);

  @override
  bool get configured => _grants.configured;

  @override
  bool get connected => _refreshToken != null;

  @override
  Future<void> prepare() async {}

  @override
  Future<bool> restore() async {
    _refreshToken ??= await _storage.read(key: _kRefresh);
    email ??= await _storage.read(key: _kEmail);
    needsSignIn.value = !connected;
    return connected;
  }

  @override
  Future<void> signIn({required String doneText}) async {
    final t = await _grants.authorize(doneText: doneText);
    t.checkDriveGranted();
    _tokens = t;
    email = t.email;
    await _keep(t.refreshToken);
    if (email != null) await _storage.write(key: _kEmail, value: email);
    needsSignIn.value = !connected;
  }

  Future<void> _keep(String? refreshToken) async {
    if (refreshToken == null || refreshToken == _refreshToken) return;
    _refreshToken = refreshToken;
    await _storage.write(key: _kRefresh, value: refreshToken);
  }

  @override
  Future<void> signOut() async {
    email = null;
    await _forgetSession();
    await _storage.delete(key: _kEmail);
  }

  @override
  void tokenRefused() => _tokens = null; // the next one is renewed

  Future<void> _forgetSession() async {
    _refreshToken = null;
    _tokens = null;
    needsSignIn.value = true;
    await _storage.delete(key: _kRefresh);
  }

  @override
  Future<String?> accessToken() async {
    if (_tokens case final t? when t.fresh) return t.accessToken;
    if (!await restore()) return null;
    try {
      final t = _tokens = await _grants.refresh(_refreshToken!);
      await _keep(t.refreshToken);
      return t.accessToken;
    } on GrantRefused {
      // Forget it, so the app shows as disconnected instead of failing forever.
      await _forgetSession();
      return null;
    }
  }
}
