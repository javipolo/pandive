// Axis labels of the profile chart: the one at the end of the time axis is
// left out when it would run into the previous one.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/widgets/detail/profile_chart.dart';
import 'package:pandive/l10n/app_localizations.dart';

void main() {
  Future<void> pump(WidgetTester tester, int minutes) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: ProfileChart(
        key: ValueKey(minutes),
        profile: DiveProfile(
          intervalSeconds: 60,
          timesMinutes: [for (var i = 0; i <= minutes; i++) i.toDouble()],
          depths: [for (var i = 0; i <= minutes; i++) i == 0 ? 0 : 18],
          temps: [for (var i = 0; i <= minutes; i++) i == 0 ? 19 : 15],
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('end of the time axis', (tester) async {
    await pump(tester, 123);
    expect(find.text('120min'), findsOneWidget);
    expect(find.text('123min'), findsNothing);
    await pump(tester, 120); // exactly on a mark: kept
    expect(find.text('120min'), findsOneWidget);
    await pump(tester, 49); // far from the 40: kept
    expect(find.text('40min'), findsOneWidget);
    expect(find.text('49min'), findsOneWidget);
  });
}
