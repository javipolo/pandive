// The Drive screen when the stored session can't be read (no keyring).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/features/backup/screens/backup_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';
import 'package:material_ui/material_ui.dart';

import '../support/pump_screen.dart';

void main() {
  final t = AppLocalizationsEn();
  Future<void> open(WidgetTester tester, Object? Function() read) async {
    const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(storage, (_) async => read());
    addTearDown(() => m.setMockMethodCallHandler(storage, null));
    final settings = (await tester.runAsync(testSettings))!;
    await pumpScreen(
        tester, BackupScreen(settings: settings, onReplaceContent: (_) async {}),
        settle: false);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('without a session it offers to connect', (tester) async {
    await open(tester, () => null);
    expect(find.text(t.notConnected), findsOne);
    expect(find.text(t.connectAccount), findsOne);
  }, variant: onLinux);

  testWidgets('if the session cannot be read it says so and stops waiting',
      (tester) async {
    await open(tester, () => throw PlatformException(code: 'Libsecret error'));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(t.connectAccount), findsOne);
    expect(find.byType(SnackBar), findsOne);
  }, variant: onLinux);
}
