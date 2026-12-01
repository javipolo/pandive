/// "Is there a newer PanDive?": asks GitHub for the latest release and compares
/// it with the running build ([appVersion]). The result lives in
/// [availableUpdate] so the About screen and the drawer can show it.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:pandive/core/build_info.dart';
import 'package:pandive/core/platform.dart';

const repoUrl = 'https://github.com/javipolo/pandive';
const releasesUrl = '$repoUrl/releases';
const _latestApi =
    'https://api.github.com/repos/javipolo/pandive/releases/latest';

/// A published release newer than the running one.
class AppUpdate {
  final String version; // without the "v"
  final String pageUrl; // release page
  final String? apkUrl; // Android APK asset, if the release has one
  const AppUpdate(
      {required this.version, required this.pageUrl, this.apkUrl});
}

/// Set when a newer release was found (null: up to date or unknown).
final ValueNotifier<AppUpdate?> availableUpdate = ValueNotifier(null);

/// (major, minor, patch) at the start of [v] ("v1.2.3", "1.2.3-4-gabc"),
/// or null if it isn't a version ("dev").
(int, int, int)? parseVersion(String v) {
  final m = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)').firstMatch(v.trim());
  if (m == null) return null;
  return (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// Is [latest] strictly newer than [current]? False if either is unknown
/// (dev builds never nag). A build past a tag ("1.0.4-3-gabc") counts as
/// that tag.
bool isNewerVersion(String latest, String current) {
  final a = parseVersion(latest), b = parseVersion(current);
  if (a == null || b == null) return false;
  if (a.$1 != b.$1) return a.$1 > b.$1;
  if (a.$2 != b.$2) return a.$2 > b.$2;
  return a.$3 > b.$3;
}

/// Reads GitHub's "latest release" JSON; null if it isn't newer than
/// [current].
AppUpdate? updateFromReleaseJson(Map<String, dynamic> j, String current) {
  final tag = j['tag_name'] as String? ?? '';
  if (!isNewerVersion(tag, current)) return null;
  String? apk;
  for (final a in (j['assets'] as List? ?? const [])) {
    final m = a as Map<String, dynamic>;
    final name = m['name'] as String? ?? '';
    if (name.toLowerCase().endsWith('.apk')) {
      apk = m['browser_download_url'] as String?;
      break;
    }
  }
  return AppUpdate(
    version: tag.replaceFirst(RegExp('^v'), ''),
    pageUrl: j['html_url'] as String? ?? releasesUrl,
    apkUrl: apk,
  );
}

bool _checked = false;

/// Checks once per app run (Android and Linux; not web, dev or Play builds).
/// Silent: any network or parse failure just leaves [availableUpdate] null.
Future<void> checkForUpdate({bool force = false}) async {
  if (!updaterEnabled || isWeb || parseVersion(appVersion) == null) return;
  if (_checked && !force) return;
  _checked = true;
  try {
    final r = await http.get(Uri.parse(_latestApi), headers: {
      'Accept': 'application/vnd.github+json',
    }).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return;
    availableUpdate.value = updateFromReleaseJson(
        jsonDecode(r.body) as Map<String, dynamic>, appVersion);
  } catch (e) {
    debugPrint('update check failed: $e');
  }
}
