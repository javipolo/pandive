import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/sync/widgets/web_storage_notice.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

// The strip lives in MaterialApp.builder, above the Navigator (no Overlay):
// its close button's tooltip used to throw and turn the web page grey.
Future<Settings> _pump(WidgetTester tester, Map<String, Object> prefs,
    {bool kept = true}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final s = await Settings.load();
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => Column(children: [
      WebStorageNotice(settings: s, storageKept: kept),
      Expanded(child: child!),
    ]),
    home: const Scaffold(body: Text('dives')),
  ));
  await tester.pump();
  return s;
}

void main() {
  testWidgets('notice strip builds above the Navigator', (tester) async {
    await _pump(tester, {});
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.text('dives'), findsOneWidget);
    final h = tester.getSize(find.byType(WebStorageNotice)).height;
    expect(h, greaterThan(0));
    expect(h, lessThan(100));
  });

  testWidgets('without storage it warns, dismissed or not', (tester) async {
    await _pump(tester, {'web_notice_dismissed': true}, kept: false);
    expect(find.text(AppLocalizationsEn().webStorageNone), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('dismissed notice takes no space', (tester) async {
    await _pump(tester, {'web_notice_dismissed': true});
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(WebStorageNotice)).height, 0);
  });
}
