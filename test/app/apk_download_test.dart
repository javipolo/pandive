// Downloading the update that Android then installs.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pandive/core/services/apk_update_install.dart';

import '../support/pump_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('pandive_apk');
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  Future<String> download(http.Response answer,
          {void Function(int, int)? onProgress}) =>
      http.runWithClient(
          () => downloadApk('https://x.test/a.apk', onProgress: onProgress),
          () => MockClient((_) async => answer));

  test('replaces an older download and reports how much is done', () async {
    useAppDir(dir);
    final old = File('${dir.path}/updates/old.apk')
      ..createSync(recursive: true);
    (int, int)? last;
    final path = await download(http.Response.bytes([1, 2, 3], 200),
        onProgress: (done, total) => last = (done, total));
    expect(File(path).readAsBytesSync(), [1, 2, 3]);
    expect(last, (3, 3));
    expect(old.existsSync(), isFalse);
  });

  test('an error page is not taken for the APK', () async {
    useAppDir(dir);
    await expectLater(download(http.Response('no', 404)),
        throwsA(isA<HttpException>()));
    expect(Directory('${dir.path}/updates').listSync(), isEmpty);
  });
}
