// The Google session kept between runs (Android, Linux), with a fake Google.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pandive/core/services/drive/auth/drive_auth.dart';
import 'package:pandive/core/services/drive/auth/oauth_tokens.dart';
import 'package:pandive/core/services/drive/auth/stored_drive_auth.dart';

class _Google implements OAuthGrants {
  var life = const Duration(hours: 1);
  Object? failure;
  List<String>? scopes; // granted; null = Google doesn't say
  final calls = <String>[];

  @override
  bool get configured => true;

  Future<OAuthTokens> _answer(String call, String? refresh) async {
    calls.add(call);
    if (failure case final f?) throw f;
    return OAuthTokens('access${calls.length}', DateTime.now().add(life),
        // {"email":"a@b.c"}
        refresh, 'x.eyJlbWFpbCI6ImFAYi5jIn0.x', scopes);
  }

  @override
  Future<OAuthTokens> authorize({String doneText = ''}) =>
      _answer('authorize', 'r1');

  @override
  Future<OAuthTokens> refresh(String refreshToken) =>
      _answer('refresh $refreshToken', 'r2');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Google google;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    google = _Google();
  });

  test('nothing stored: needs the user', () async {
    final auth = StoredDriveAuth(google);
    expect(await auth.accessToken(), isNull);
    expect(auth.needsSignIn.value, isTrue);
    expect(google.calls, isEmpty);
  });

  test('the session outlives the run, and renews itself', () async {
    final first = StoredDriveAuth(google);
    await first.signIn(doneText: '');
    expect(first.connected, isTrue);
    expect(first.email, 'a@b.c');
    expect(await first.accessToken(), 'access1');

    final second = StoredDriveAuth(google);
    expect(await second.restore(), isTrue);
    expect(second.email, 'a@b.c');
    expect(await second.accessToken(), 'access2');
    expect(await second.accessToken(), 'access2'); // still good: not asked again
    expect(google.calls, ['authorize', 'refresh r1']);

    google.life = const Duration(minutes: 1); // about to expire
    final third = StoredDriveAuth(google);
    await third.accessToken();
    await third.accessToken();
    expect(google.calls.skip(2), ['refresh r2', 'refresh r2']);
  });

  test('closing the Google page leaves it disconnected', () async {
    google.failure = const DriveSignInCancelled();
    final auth = StoredDriveAuth(google);
    await expectLater(auth.signIn(doneText: ''), throwsA(isA<DriveSignInCancelled>()));
    expect(auth.connected, isFalse);
  });

  test('signing in without the box for Drive is told, and keeps nothing',
      () async {
    google.scopes = ['email', 'openid'];
    final auth = StoredDriveAuth(google);
    await expectLater(
        auth.signIn(doneText: ''), throwsA(isA<DrivePermissionMissing>()));
    expect(auth.connected, isFalse);
    expect(await StoredDriveAuth(google).restore(), isFalse);

    google.scopes = driveScopes;
    await auth.signIn(doneText: '');
    expect(auth.connected, isTrue);
  });

  test('access revoked: forgets the session; no network: keeps it', () async {
    await StoredDriveAuth(google).signIn(doneText: '');
    google.failure = StateError('down');
    await expectLater(
        StoredDriveAuth(google).accessToken(), throwsA(isA<StateError>()));
    expect(await StoredDriveAuth(google).restore(), isTrue);

    google.failure = const GrantRefused();
    final auth = StoredDriveAuth(google);
    expect(await auth.accessToken(), isNull);
    expect(auth.needsSignIn.value, isTrue);
    expect(auth.email, 'a@b.c'); // still known, to sign in again
    final next = StoredDriveAuth(google);
    expect(await next.restore(), isFalse);
    expect(next.email, 'a@b.c');
  });
}
