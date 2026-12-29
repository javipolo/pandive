import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Widget tests that must not call the Android plugins (tests run as Android
/// unless told otherwise).
const onLinux = TargetPlatformVariant({TargetPlatform.linux});

/// Default settings, with [values] stored beforehand.
Future<Settings> testSettings([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return Settings.load();
}

/// Shows [screen] in English, in a phone-shaped window tall enough for the
/// long menus.
Future<void> pumpScreen(WidgetTester tester, Widget screen,
    {bool settle = true}) async {
  tester.view.physicalSize = const Size(500, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: screen,
  ));
  if (settle) await tester.pumpAndSettle();
}

/// Opens a first screen whose "go" button runs [action], and taps it: for what
/// needs a screen underneath to go back to. [settle] as in [pumpScreen].
Future<void> pumpAndGo(
    WidgetTester tester, Future<void> Function(BuildContext) action,
    {bool settle = true}) async {
  await pumpScreen(
      tester,
      Scaffold(
          body: Builder(
              builder: (context) => TextButton(
                  onPressed: () => action(context), child: const Text('go')))));
  await tester.tap(find.text('go'));
  if (settle) await tester.pumpAndSettle();
}

/// Taps the last [finder] match (the one on top, with a dialog open).
Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) =>
    tapOn(tester, find.text(text));

/// Makes [dir] the app's documents and temporary folder.
void useAppDir(Directory dir) {
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
  addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
}
