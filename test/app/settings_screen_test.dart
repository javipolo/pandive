import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/settings/screens/settings_screen.dart';
import 'package:pandive/features/settings/widgets/merge_gap_control.dart';
import 'package:pandive/features/settings/widgets/night_hours_control.dart';
import 'package:pandive/features/settings/widgets/text_scale_control.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  late Settings settings;

  Future<void> open(WidgetTester tester) async {
    db = tempLogbook();
    newDive(db, DateTime(2024, 1, 1), number: 1);
    newDive(db, DateTime(2024, 1, 2), number: 2);
    settings = await testSettings();
    await pumpScreen(tester,
        SettingsScreen(settings: settings, db: db, onChangeDb: () {}));
  }

  Finder button(Type control, IconData icon) => find.descendant(
      of: find.byType(control), matching: find.byIcon(icon));

  testWidgets('changes are shown at once and kept for the next start',
      (tester) async {
    await open(tester);
    final gap = settings.mergeGapMinutes, scale = settings.textScale;
    await tapOn(tester, button(MergeGapControl, Icons.add));
    expect(find.text('${gap + 1} min'), findsOneWidget);
    await tapOn(tester, button(TextScaleControl, Icons.add));
    expect(settings.textScale, closeTo(scale + 0.1, 1e-9));
    final again = await Settings.load();
    expect(again.mergeGapMinutes, gap + 1);
    expect(again.textScale, closeTo(scale + 0.1, 1e-9));
    await tapText(tester, t.reset);
    expect(settings.textScale, Settings.defaultTextScale);
  }, variant: onLinux);

  testWidgets('the hours of the night go around midnight', (tester) async {
    await open(tester);
    settings.setNightEndHour(0);
    await tester.pumpAndSettle();
    await tapOn(tester, button(NightHoursControl, Icons.remove)); // "until"
    expect(settings.nightEndHour, 23);
    expect(find.text('23:00'), findsOneWidget);
  }, variant: onLinux);

  testWidgets('repeating the gear is on until turned off', (tester) async {
    await open(tester);
    expect(db.repeatsGear, isTrue);
    await tester.scrollUntilVisible(find.text(t.repeatGear), 200);
    await tapText(tester, t.repeatGear);
    expect(db.repeatsGear, isFalse);
  }, variant: onLinux);

  testWidgets('another first number renumbers the dives', (tester) async {
    await open(tester);
    await tapText(tester, t.firstDiveNumber);
    await tester.enterText(find.byType(TextField), '101');
    await tapText(tester, t.save);
    expect([for (final d in db.listDives()) d.number], [102, 101]);
    expect(find.text(t.renumberResult(2)), findsOneWidget);
  }, variant: onLinux);
}
