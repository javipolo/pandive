/// Google OAuth on Android, with `flutter_appauth`. It works without an
/// Activity too, so the background backup can renew its access.
library;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_appauth/flutter_appauth.dart';

import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';

/// OAuth client ID **of type iOS** of the Google Cloud project (no secret; gives the
/// reversed scheme `com.googleusercontent.apps.<id>`). Pass it with
/// `--dart-define=GDRIVE_NATIVE_CLIENT_ID=...`. It is not secret.
const _clientId = String.fromEnvironment('GDRIVE_NATIVE_CLIENT_ID');

// Explicit Google endpoints (no discovery: avoids fetching
// accounts.google.com/.well-known, fragile in the background isolate).
const _serviceConfig = AuthorizationServiceConfiguration(
  authorizationEndpoint: 'https://accounts.google.com/o/oauth2/v2/auth',
  tokenEndpoint: 'https://oauth2.googleapis.com/token',
);

class AppAuthGrants implements OAuthGrants {
  const AppAuthGrants();

  static const _appAuth = FlutterAppAuth();

  @override
  bool get configured => _clientId.isNotEmpty;

  // reversed scheme from the client id -> AppAuth redirect.
  static String get _redirectUrl {
    final id = _clientId.replaceAll('.apps.googleusercontent.com', '');
    return 'com.googleusercontent.apps.$id:/oauth2redirect';
  }

  @override
  Future<OAuthTokens> authorize(List<String> scopes,
      {String doneText = ''}) async {
    try {
      return _tokens(await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          _clientId,
          _redirectUrl,
          serviceConfiguration: _serviceConfig,
          scopes: scopes,
          promptValues: const ['consent'],
          additionalParameters: const {'access_type': 'offline'},
        ),
      ));
    } on FlutterAppAuthUserCancelledException {
      throw const DriveSignInCancelled();
    }
  }

  @override
  Future<OAuthTokens> refresh(String refreshToken, List<String> scopes) async {
    try {
      return _tokens(await _appAuth.token(TokenRequest(
        _clientId,
        _redirectUrl,
        serviceConfiguration: _serviceConfig,
        scopes: scopes,
        refreshToken: refreshToken,
      )));
    } on PlatformException catch (e) {
      // It only comes in the text.
      if ('$e'.contains('invalid_grant')) throw const GrantRefused();
      rethrow;
    }
  }

  static OAuthTokens _tokens(TokenResponse r) => OAuthTokens(
      r.accessToken ?? (throw StateError('OAuth: no access token')),
      r.accessTokenExpirationDateTime,
      r.refreshToken,
      r.idToken);
}
