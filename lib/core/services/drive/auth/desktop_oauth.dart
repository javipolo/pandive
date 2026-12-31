/// Google OAuth for desktop (Linux), where there is no flutter_appauth:
/// "loopback" flow with PKCE. Opens the system browser, collects the code
/// on an ephemeral HTTP server on 127.0.0.1 and exchanges it for tokens.
/// Requires an OAuth client of type **Desktop app** (it has a client secret
/// that Google doesn't consider confidential in installed apps).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';

const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
const _tokenEndpoint = 'https://oauth2.googleapis.com/token';

/// OAuth **Desktop app** client (same Google Cloud project as the others, so it
/// sees the same backups). Via `--dart-define=GDRIVE_DESKTOP_CLIENT_ID=...` /
/// `..._SECRET=...`.
const _clientId = String.fromEnvironment('GDRIVE_DESKTOP_CLIENT_ID');
const _clientSecret = String.fromEnvironment('GDRIVE_DESKTOP_CLIENT_SECRET');

class DesktopOAuth implements OAuthGrants {
  const DesktopOAuth();

  @override
  bool get configured => _clientId.isNotEmpty && _clientSecret.isNotEmpty;

  /// Not answered in 5 minutes counts as cancelled: closing the browser tab
  /// tells us nothing.
  @override
  Future<OAuthTokens> authorize({String doneText = ''}) async {
    final verifier = _random(64);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final state = _random(24);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirect = 'http://127.0.0.1:${server.port}';
    try {
      final url = Uri.parse(_authEndpoint).replace(queryParameters: {
        'client_id': _clientId,
        'redirect_uri': redirect,
        'response_type': 'code',
        'scope': driveScopes.join(' '),
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'access_type': 'offline',
        'prompt': 'consent',
      });
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw const HttpException('Could not open the browser');
      }
      final code = await _awaitCode(server, state, doneText).timeout(
          const Duration(minutes: 5),
          onTimeout: () => throw const DriveSignInCancelled());
      return await _token({
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': redirect,
        'code_verifier': verifier,
      });
    } finally {
      await server.close(force: true);
    }
  }

  @override
  Future<OAuthTokens> refresh(String refreshToken) => _token({
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
      });

  // Waits for Google's redirect: the request that carries our [state]. Anything
  // else (the favicon, another program knocking on the port) is turned away.
  // The browser only reads [doneText] if there is a code.
  Future<String> _awaitCode(
      HttpServer server, String state, String doneText) async {
    await for (final req in server) {
      final q = req.uri.queryParameters;
      final code = q['code'], error = q['error'];
      if (q['state'] != state || (code == null && error == null)) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        continue;
      }
      req.response.headers.contentType = ContentType.html;
      req.response.write('<!doctype html><meta charset="utf-8">'
          '<body style="font-family:sans-serif;text-align:center;padding-top:4em">'
          '<h2>Pandive</h2>'
          '<p>${error == null ? htmlEscape.convert(doneText) : ''}</p></body>');
      await req.response.close();
      if (error == 'access_denied') throw const DriveSignInCancelled();
      if (error != null) throw HttpException('OAuth: $error');
      return code!;
    }
    throw const HttpException('OAuth: server closed');
  }

  Future<OAuthTokens> _token(Map<String, String> params) async {
    final res = await http.post(Uri.parse(_tokenEndpoint), body: {
      ...params,
      'client_id': _clientId,
      'client_secret': _clientSecret,
    });
    if (res.statusCode != 200) {
      if (res.body.contains('invalid_grant')) throw const GrantRefused();
      debugPrint('OAuth token: ${res.body}');
      throw HttpException('OAuth token ${res.statusCode}');
    }
    return OAuthTokens.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static String _random(int n) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final r = Random.secure();
    return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
  }
}
