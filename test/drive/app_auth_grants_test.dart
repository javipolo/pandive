// Google's sign-in on Android, answering as the AppAuth plugin does.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/services/drive/auth/app_auth_grants.dart';
import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('crossingthestreams.io/flutter_appauth');
  const grants = AppAuthGrants();
  late MethodCall asked;

  void answer(Map<String, Object?> Function() reply) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        asked = call;
        return reply();
      });

  Never fail(Map<String, String> details) => throw PlatformException(
      code: 'failed', message: 'no', details: details);

  test('signing in keeps the tokens and what was granted', () async {
    final expiry = DateTime(2030);
    answer(() => {
          'accessToken': 'a',
          'refreshToken': 'r',
          'accessTokenExpirationTime': expiry.millisecondsSinceEpoch,
          'scopes': driveScopes,
        });
    final tokens = await grants.authorize();
    expect(tokens.accessToken, 'a');
    expect(tokens.refreshToken, 'r');
    expect(tokens.expiresAt, expiry);
    expect(tokens.scopes, driveScopes);
    final sent = asked.arguments as Map<dynamic, dynamic>;
    expect(sent['scopes'], driveScopes);
    // Without these Google gives no refresh token.
    expect(sent['promptValues'], ['consent']);
    expect(sent['additionalParameters'], {'access_type': 'offline'});
  });

  test('cancelling is not an error', () async {
    answer(() => fail({'user_did_cancel': 'true'}));
    await expectLater(
        grants.authorize(), throwsA(isA<DriveSignInCancelled>()));
  });

  test('a refused session is told from the network failing', () async {
    answer(() => fail({'error': 'invalid_grant'}));
    await expectLater(grants.refresh('r'), throwsA(isA<GrantRefused>()));
    answer(() => fail({'error': 'network'}));
    await expectLater(grants.refresh('r'), throwsA(isA<PlatformException>()));
  });

  test('an answer without a token is an error', () async {
    answer(() => {});
    await expectLater(grants.refresh('r'), throwsStateError);
  });
}
