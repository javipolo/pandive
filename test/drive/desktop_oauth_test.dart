// Google sign-in on Linux: the browser and Google are played by the test, the
// local server that receives the answer is the real one.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pandive/core/services/drive/auth/desktop_oauth.dart';
import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // the browser's requests are real

  late Map<String, String> asked; // what Google's page got
  late Map<String, String> exchanged; // what the token endpoint got
  late http.Response tokens;
  String? page; // what the browser shows at the end

  /// Signs in; the browser comes back with what [answer] makes of the request.
  Future<OAuthTokens> signIn(
      Map<String, String> Function(Map<String, String>) answer) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'), (c) async {
      asked = Uri.parse((c.arguments as Map)['url'] as String).queryParameters;
      final back = Uri.parse(asked['redirect_uri']!);
      Future<String> get(Uri u) async {
        final r = await (await HttpClient().getUrl(u)).close();
        return utf8.decodeStream(r);
      }

      // Browsers also ask for this one, which isn't the answer.
      get(back.replace(path: '/favicon.ico')).then((_) async =>
          page = await get(back.replace(queryParameters: answer(asked))));
      return true;
    });
    return http.runWithClient(
        () => const DesktopOAuth().authorize(['drive'], doneText: 'a <b>'),
        () => MockClient((r) async {
              exchanged = r.bodyFields;
              return tokens;
            }));
  }

  setUp(() => tokens = http.Response(
      '{"access_token":"a","expires_in":3600,"refresh_token":"r"}', 200));

  test('exchanges the code, proving it is the one who asked', () async {
    final t = await signIn((q) => {'code': 'c', 'state': q['state']!});
    expect(t.accessToken, 'a');
    expect(t.refreshToken, 'r');
    expect(t.fresh, true);
    expect(exchanged['code'], 'c');
    expect(exchanged['redirect_uri'], asked['redirect_uri']);
    final proof = sha256.convert(ascii.encode(exchanged['code_verifier']!));
    expect(asked['code_challenge'],
        base64Url.encode(proof.bytes).replaceAll('=', ''));
  });

  test('refusing in the browser counts as cancelled', () => expectLater(
      signIn((_) => {'error': 'access_denied'}),
      throwsA(isA<DriveSignInCancelled>())));

  test('an answer to another request is not accepted', () => expectLater(
      signIn((_) => {'code': 'c', 'state': 'other'}), throwsStateError));

  test('the text shown in the browser is escaped', () async {
    await signIn((q) => {'code': 'c', 'state': q['state']!});
    await pumpEventQueue();
    expect(page, contains('a &lt;b&gt;'));
  });

  test('a session Google no longer accepts is told from other failures',
      () async {
    Future<OAuthTokens> refresh(http.Response r) => http.runWithClient(
        () => const DesktopOAuth().refresh('r', ['drive']),
        () => MockClient((_) async => r));
    await expectLater(refresh(http.Response('{"error":"invalid_grant"}', 400)),
        throwsA(isA<GrantRefused>()));
    await expectLater(refresh(http.Response('down', 503)), throwsStateError);
  });
}
