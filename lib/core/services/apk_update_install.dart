/// Downloads a release APK and hands it to Android's package installer
/// (Kotlin side: channel "pandive/update" in MainActivity).
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

const _channel = MethodChannel('pandive/update');

/// Result of [installApk].
enum ApkInstallResult { started, needsPermission }

/// Downloads [url] to the cache (cache/updates/, which the FileProvider
/// exposes), reporting (bytes done, bytes total; 0 = unknown).
Future<String> downloadApk(String url,
    {void Function(int done, int total)? onProgress}) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
  if (dir.existsSync()) dir.deleteSync(recursive: true); // old downloads
  dir.createSync(recursive: true);
  final file = File('${dir.path}/pandive-update.apk');
  final client = http.Client();
  try {
    final res = await client.send(http.Request('GET', Uri.parse(url)));
    if (res.statusCode != 200) {
      throw HttpException('HTTP ${res.statusCode}', uri: Uri.parse(url));
    }
    final total = res.contentLength ?? 0;
    final sink = file.openWrite();
    var done = 0;
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        done += chunk.length;
        onProgress?.call(done, total);
      }
    } finally {
      await sink.close();
    }
  } finally {
    client.close();
  }
  return file.path;
}

/// Opens the system installer for the APK at [path]. If PanDive may not
/// install apps yet, Android's "install unknown apps" setting is opened
/// instead and [ApkInstallResult.needsPermission] returned: retry after.
Future<ApkInstallResult> installApk(String path) async {
  final r = await _channel.invokeMethod<String>('install', {'path': path});
  return r == 'needsPermission'
      ? ApkInstallResult.needsPermission
      : ApkInstallResult.started;
}
