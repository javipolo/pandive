// Update check (app_update.dart): version comparison and GitHub release JSON.
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/services/app_update.dart';

void main() {
  test('compares versions numerically', () {
    expect(isNewerVersion('v1.0.5', '1.0.4'), isTrue);
    expect(isNewerVersion('v1.1.0', '1.0.10'), isTrue);
    expect(isNewerVersion('v2.0.0', '1.9.9'), isTrue);
    expect(isNewerVersion('v1.0.10', '1.0.9'), isTrue); // not as strings
    expect(isNewerVersion('v1.0.4', '1.0.4'), isFalse);
    expect(isNewerVersion('v1.0.3', '1.0.4'), isFalse);
  });

  test('a build past a tag counts as that tag; dev never nags', () {
    expect(isNewerVersion('v1.0.4', '1.0.4-3-gabc1234'), isFalse);
    expect(isNewerVersion('v1.0.5', '1.0.4-3-gabc1234'), isTrue);
    expect(isNewerVersion('v9.9.9', 'dev'), isFalse);
    expect(isNewerVersion('nightly', '1.0.0'), isFalse);
  });

  test('reads the latest release and its APK', () {
    final j = {
      'tag_name': 'v1.0.5',
      'html_url': 'https://github.com/javipolo/pandive/releases/tag/v1.0.5',
      'assets': [
        {'name': 'notes.txt', 'browser_download_url': 'https://x/notes.txt'},
        {'name': 'PanDive-Android-v1.0.5.apk',
          'browser_download_url': 'https://x/PanDive-Android-v1.0.5.apk'},
      ],
    };
    final u = updateFromReleaseJson(j, '1.0.4')!;
    expect(u.version, '1.0.5');
    expect(u.apkUrl, 'https://x/PanDive-Android-v1.0.5.apk');
    expect(u.pageUrl, endsWith('/v1.0.5'));
    expect(updateFromReleaseJson(j, '1.0.5'), isNull);
    expect(updateFromReleaseJson({'tag_name': 'v2.0.0'}, '1.0.0')!.apkUrl,
        isNull);
  });
}
