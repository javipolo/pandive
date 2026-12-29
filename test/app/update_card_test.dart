// "New version" card: installs on Android, opens the web page elsewhere.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/services/app_update.dart';
import 'package:pandive/features/settings/widgets/update_card.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';

void main() {
  final t = AppLocalizationsEn();
  Future<void> open(WidgetTester tester, {String? apk}) => pumpScreen(
      tester,
      Scaffold(
          body: UpdateCard(
              update: AppUpdate(
                  version: '9.0.0', pageUrl: 'https://x.test', apkUrl: apk))));

  testWidgets('offers what the platform can do', (tester) async {
    await open(tester, apk: 'https://x.test/a.apk');
    final android = defaultTargetPlatform == TargetPlatform.android;
    expect(find.text(t.updateAvailable('9.0.0')), findsOne);
    expect(find.text(t.updateInstall), android ? findsOne : findsNothing);
    expect(find.text(t.updateOpenRelease), android ? findsNothing : findsOne);
  },
      variant: const TargetPlatformVariant(
          {TargetPlatform.android, TargetPlatform.linux}));

  testWidgets('a release without APK opens its page', (tester) async {
    await open(tester);
    expect(find.text(t.updateOpenRelease), findsOne);
  });
}
