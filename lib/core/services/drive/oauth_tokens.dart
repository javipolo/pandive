/// What Google's token endpoint returns, and who can ask for it.
library;

import 'dart:convert';

class OAuthTokens {
  final String accessToken;
  final DateTime? expiresAt;
  final String? refreshToken;
  final String? idToken;
  const OAuthTokens(
      this.accessToken, this.expiresAt, this.refreshToken, this.idToken);

  factory OAuthTokens.fromJson(Map<String, dynamic> j) => OAuthTokens(
        j['access_token'] as String,
        switch (j['expires_in']) {
          final num s => DateTime.now().add(Duration(seconds: s.toInt())),
          _ => null,
        },
        j['refresh_token'] as String?,
        j['id_token'] as String?,
      );

  /// Usable for two more minutes at least.
  bool get fresh =>
      expiresAt?.isAfter(DateTime.now().add(const Duration(minutes: 2))) ??
      false;

  /// The account, from the ID token; null if it can't be read.
  String? get email {
    final parts = idToken?.split('.') ?? const [];
    if (parts.length < 2) return null;
    try {
      final payload =
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      return (jsonDecode(payload) as Map<String, dynamic>)['email'] as String?;
    } on FormatException {
      return null;
    }
  }
}

/// OAuth client that gets lasting access (a refresh token).
abstract interface class OAuthGrants {
  /// Built with its client ID?
  bool get configured;

  /// Consent in the browser. Throws `DriveSignInCancelled` if the user doesn't
  /// give it. [doneText]: what the browser tab says at the end, if it's ours.
  Future<OAuthTokens> authorize(List<String> scopes, {String doneText});

  /// New access token, without UI. Throws [GrantRefused] if Google no longer
  /// accepts [refreshToken].
  Future<OAuthTokens> refresh(String refreshToken, List<String> scopes);
}

/// The refresh token no longer works: access revoked, password changed, unused
/// for months.
class GrantRefused implements Exception {
  const GrantRefused();
  @override
  String toString() => 'Google access expired or revoked';
}
