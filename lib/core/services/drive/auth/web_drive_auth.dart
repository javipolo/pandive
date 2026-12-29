/// Drive session in the browser: the access token (~1 h) lives in memory only.
/// Only the account email is kept (localStorage), as the login hint: on the
/// next visit, or after expiry, one tap on Reconnect gets a new token without
/// the account/consent screens.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';
import 'package:pandive/core/services/drive/auth/web_oauth.dart';

/// OAuth client of type **Web application** (same Google Cloud project as the
/// native clients, so drive.file sees the same files). Not secret.
const _clientId = String.fromEnvironment('GDRIVE_WEB_CLIENT_ID');

const _kEmail = 'web_drive_email';

class WebDriveAuth implements DriveAuth {
  OAuthTokens? _tokens;
  Timer? _expiry;

  @override
  String? email; // kept after expiry as the login hint

  @override
  final ValueNotifier<bool> needsSignIn = ValueNotifier(true);

  @override
  bool get configured => _clientId.isNotEmpty;

  @override
  bool get connected => _tokens?.fresh ?? false;

  /// Preloads Google's script (or the browser would block the popup) and reads
  /// the remembered account.
  @override
  Future<void> prepare() async {
    initWebOAuth().ignore(); // signIn waits for it, and fails if it failed
    email = (await SharedPreferences.getInstance()).getString(_kEmail);
  }

  @override
  Future<bool> restore() async => connected; // tokens don't outlive the page

  @override
  Future<void> signIn({String doneText = ''}) async {
    final t = await requestWebToken(_clientId, driveScopes,
        loginHint: email, prompt: email == null ? null : '');
    _tokens = t;
    email = await _fetchEmail(t.accessToken) ?? email;
    if (email case final e?) {
      await (await SharedPreferences.getInstance()).setString(_kEmail, e);
    }
    _expiry?.cancel();
    final left = t.expiresAt!
        .subtract(const Duration(minutes: 2))
        .difference(DateTime.now());
    _expiry = Timer(left.isNegative ? Duration.zero : left,
        () => needsSignIn.value = true);
    needsSignIn.value = false;
  }

  @override
  Future<void> signOut() async {
    if (_tokens case final t?) revokeWebToken(t.accessToken);
    _tokens = null;
    email = null;
    _expiry?.cancel();
    needsSignIn.value = true;
    await (await SharedPreferences.getInstance()).remove(_kEmail);
  }

  @override
  Future<String?> accessToken() async =>
      connected ? _tokens!.accessToken : null;

  /// The account, only to show it and as a hint: null if it can't be read.
  static Future<String?> _fetchEmail(String token) async {
    try {
      final r = await http.get(
          Uri.parse('https://www.googleapis.com/oauth2/v3/userinfo'),
          headers: {'Authorization': 'Bearer $token'});
      if (r.statusCode != 200) return null;
      return (jsonDecode(r.body) as Map<String, dynamic>)['email'] as String?;
    } catch (e) {
      debugPrint('Google account email: $e');
      return null;
    }
  }
}
