// The Drive screen: connecting, disconnecting and a session that can't be read
// (no keyring).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/backup/screens/backup_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';
import 'package:material_ui/material_ui.dart';

import '../support/pump_screen.dart';

void main() {
  final t = AppLocalizationsEn();
  Future<Settings> open(WidgetTester tester, Object? Function() read,
      [Map<String, Object> prefs = const {}]) async {
    const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(storage, (_) async => read());
    addTearDown(() => m.setMockMethodCallHandler(storage, null));
    final settings = (await tester.runAsync(() => testSettings(prefs)))!;
    await pumpScreen(
        tester, BackupScreen(settings: settings, onReplaceContent: (_) async {}),
        settle: false);
    await tester.pump();
    await tester.pump();
    return settings;
  }

  testWidgets('without a session it offers to connect', (tester) async {
    await open(tester, () => null);
    expect(find.text(t.notConnected), findsOne);
    expect(find.text(t.connectAccount), findsOne);
  }, variant: onLinux);

  testWidgets('disconnecting turns the automatic backup off', (tester) async {
    final settings = await open(tester, () => 'stored', {'backup_auto': true});
    expect(settings.autoBackup, isTrue);
    await tapText(tester, t.disconnect);
    expect(find.text(t.connectAccount), findsOne);
    expect(settings.autoBackup, isFalse);
  }, variant: onLinux);

  testWidgets('if the session cannot be read it says so and stops waiting',
      (tester) async {
    await open(tester, () => throw PlatformException(code: 'Libsecret error'));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(t.connectAccount), findsOne);
    expect(find.byType(SnackBar), findsOne);
  }, variant: onLinux);
}
