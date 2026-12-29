/// Native stub of the browser OAuth (never called off the web).
library;

import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';

Future<void> initWebOAuth() async {}

Future<OAuthTokens> requestWebToken(String clientId, List<String> scopes,
        {String? loginHint, String? prompt}) =>
    throw UnsupportedError('requestWebToken is web only');

void revokeWebToken(String accessToken) {}
