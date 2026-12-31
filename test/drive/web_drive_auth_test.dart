// The Google session in the browser, with a fake popup.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';
import 'package:pandive/core/services/drive/auth/web_drive_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<({String? hint, String? prompt})> popups;
  late List<String> granted;
  Object? failure;
  late http.Response account;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    popups = [];
    granted = driveScopes;
    failure = null;
    account = http.Response('{"email":"a@b.c"}', 200);
  });

  WebDriveAuth session() => WebDriveAuth((_, {loginHint, prompt}) async {
        popups.add((hint: loginHint, prompt: prompt));
        if (failure case final f?) throw f;
        return OAuthTokens('t', DateTime.now().add(const Duration(hours: 1)),
            null, null, granted);
      });

  Future<void> signIn(WebDriveAuth auth) => http.runWithClient(
      () => auth.signIn(doneText: ''), () => MockClient((_) async => account));

  test('remembers the account, so the next visit takes one tap', () async {
    final first = session();
    await signIn(first);
    expect(first.connected, isTrue);
    expect(first.needsSignIn.value, isFalse);
    expect(await first.accessToken(), 't');

    final next = session();
    await next.prepare();
    expect(next.email, 'a@b.c');
    expect(next.connected, isFalse); // the token was only in memory
    await signIn(next);
    expect(popups, [(hint: null, prompt: null), (hint: 'a@b.c', prompt: '')]);

    await next.signOut();
    expect(await next.accessToken(), isNull);
    final last = session();
    await last.prepare();
    expect(last.email, isNull);
  });

  test('without knowing the account it connects all the same', () async {
    account = http.Response('no', 500);
    final auth = session();
    await signIn(auth);
    expect(auth.connected, isTrue);
    expect(auth.email, isNull);
  });

  test('closing the popup, or leaving Drive out, does not connect', () async {
    final auth = session();
    failure = const DriveSignInCancelled();
    await expectLater(signIn(auth), throwsA(isA<DriveSignInCancelled>()));
    failure = null;
    granted = ['email', 'openid'];
    await expectLater(signIn(auth), throwsA(isA<DrivePermissionMissing>()));
    expect(auth.connected, isFalse);
    expect(auth.needsSignIn.value, isTrue);
  });

  testWidgets('says when the access is about to end', (tester) async {
    final auth = session();
    await signIn(auth);
    await tester.pump(const Duration(minutes: 57));
    expect(auth.needsSignIn.value, isFalse);
    await tester.pump(const Duration(minutes: 2));
    expect(auth.needsSignIn.value, isTrue);
  });

  test('a token Google refuses is not used again', () async {
    final auth = session();
    await signIn(auth);
    auth.tokenRefused();
    expect(auth.needsSignIn.value, isTrue);
    expect(await auth.accessToken(), isNull);
  });
}
