import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/settings/widgets/debug_log_control.dart';
import 'package:pandive/l10n/app_localizations.dart';

void main() {
  testWidgets('debug log is off by default; once on, the log can be sent',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await Settings.load();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('pandive/dc'), (_) async => null); // no log file
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: AnimatedBuilder(
          animation: settings,
          builder: (_, _) => DebugLogControl(settings: settings),
        ),
      ),
    ));
    expect(settings.dcDebugLog, isFalse);
    expect(find.text('Send the log'), findsNothing);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(settings.dcDebugLog, isTrue);

    await tester.tap(find.text('Send the log'));
    await tester.pump();
    expect(find.text('No log yet: repeat the download first'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
