/// Browser OAuth with Google Identity Services. The SDK is loaded at startup
/// ([initWebOAuth]) so the popup opens straight from the user's click.
library;

import 'dart:async';

import 'package:google_identity_services_web/loader.dart';
import 'package:google_identity_services_web/oauth2.dart';

import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';

Future<void>? _sdk;

/// Loads the Google script, once. If it can't (offline, blocked) the loader
/// never answers: after a while it counts as failed, and the next call retries.
Future<void> initWebOAuth() => _sdk ??= loadWebSdk()
        .timeout(const Duration(seconds: 15))
        .onError((Object e, _) {
      _sdk = null;
      throw e;
    });

/// Opens Google's popup (account choice / consent) and returns a token.
/// Call it from a user action, or the browser blocks the popup. [prompt]
/// `''` with a [loginHint] skips the account/consent screens when already
/// granted (the popup closes by itself). Throws [DriveSignInCancelled] if the
/// user closes it or refuses.
Future<OAuthTokens> requestWebToken(String clientId,
    {String? loginHint, String? prompt}) async {
  await initWebOAuth();
  final done = Completer<OAuthTokens>();
  void fail(Object e) {
    if (!done.isCompleted) done.completeError(e);
  }

  final client = oauth2.initTokenClient(TokenClientConfig(
    client_id: clientId,
    scope: driveScopes,
    login_hint: loginHint,
    prompt: prompt,
    callback: (r) {
      final token = r.access_token;
      if (r.error != null || token == null) {
        return fail(r.error == 'access_denied'
            ? const DriveSignInCancelled()
            : StateError(
                r.error_description ?? r.error ?? 'no access token'));
      }
      if (!done.isCompleted) {
        done.complete(OAuthTokens(
            token,
            DateTime.now().add(Duration(seconds: r.expires_in ?? 3600)),
            null,
            null,
            r.scope));
      }
    },
    error_callback: (e) => fail(
        e?.type == GoogleIdentityServicesErrorType.popup_closed
            ? const DriveSignInCancelled()
            : StateError(e?.message ?? e?.type.name ?? 'oauth error')),
  ));
  client.requestAccessToken();
  return done.future;
}
