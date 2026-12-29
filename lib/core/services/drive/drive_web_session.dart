/// Google Drive session in the browser: the access token (~1 h) lives in
/// memory only, shared by every DriveBackupService instance. Only the
/// account email is kept (localStorage), as the login hint: on the next
/// visit, or after expiry, one tap on Reconnect gets a new token without the
/// account/consent screens.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pandive/core/services/drive/web_oauth.dart';

/// OAuth client of type **Web application** (same Google Cloud project as the
/// native clients, so drive.file sees the same files). Not secret.
const webClientId = String.fromEnvironment('GDRIVE_WEB_CLIENT_ID');

class DriveWebSession {
  DriveWebSession._();

  static const _kEmail = 'web_drive_email';

  static String? _token;
  static DateTime? _expiresAt;
  static String? _email; // kept after expiry as the login hint
  static Timer? _expiry;

  /// True while there is a usable token; flips to false when it expires.
  static final ValueNotifier<bool> connected = ValueNotifier(false);

  static String? get email => _email;

  /// Reads the remembered account (call once at startup, web only).
  static Future<void> restore() async {
    _email = (await SharedPreferences.getInstance()).getString(_kEmail);
  }

  /// Valid token (with a 2-minute margin), or null if absent/expired.
  static String? get token {
    final exp = _expiresAt;
    if (_token == null || exp == null) return null;
    return exp.isAfter(DateTime.now().add(const Duration(minutes: 2)))
        ? _token
        : null;
  }

  static bool get active => token != null;

  /// Popup sign-in (needs a user action). Throws on failure/cancel.
  static Future<void> signIn(List<String> scopes) async {
    final t = await requestWebToken(webClientId, scopes,
        loginHint: _email, prompt: _email == null ? null : '');
    _token = t.accessToken;
    _expiresAt = t.expiresAt;
    _email = await _fetchEmail(t.accessToken) ?? _email;
    final prefs = await SharedPreferences.getInstance();
    if (_email != null) await prefs.setString(_kEmail, _email!);
    _expiry?.cancel();
    final left = t.expiresAt
        .subtract(const Duration(minutes: 2))
        .difference(DateTime.now());
    _expiry = Timer(left.isNegative ? Duration.zero : left,
        () => connected.value = false);
    connected.value = true;
  }

  static void signOut() {
    final t = _token;
    if (t != null) revokeWebToken(t);
    _token = _expiresAt = _email = null;
    _expiry?.cancel();
    connected.value = false;
    SharedPreferences.getInstance().then((p) => p.remove(_kEmail));
  }

  static Future<String?> _fetchEmail(String token) async {
    try {
      final r = await http.get(
          Uri.parse('https://www.googleapis.com/oauth2/v3/userinfo'),
          headers: {'Authorization': 'Bearer $token'});
      if (r.statusCode != 200) return null;
      return (jsonDecode(r.body) as Map<String, dynamic>)['email'] as String?;
    } catch (_) {
      return null;
    }
  }
}
