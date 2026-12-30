// The statistics tab and those of a selection.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/dives/screens/dive_detail_screen.dart';
import 'package:pandive/features/plan/screens/plan_dive_screen.dart';
import 'package:pandive/features/stats/screens/selection_stats_screen.dart';
import 'package:pandive/features/stats/screens/stats_tab.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  setUp(() {
    db = tempLogbook();
    newDive(db, DateTime(2022, 6, 1, 10),
        maxDepth: 30.5, durationMin: 40, waterTemp: 14, place: 'Medes');
    newDive(db, DateTime(2024, 6, 1, 10),
        maxDepth: 12, durationMin: 75, waterTemp: 22);
  });

  testWidgets('totals, records and the next milestone', (tester) async {
    await pumpScreen(tester, Scaffold(body: StatsTab(db: db)));
    expect(find.text('1h 55m'), findsOne);
    expect(find.text('30.5 m'), findsWidgets);
    expect(find.text(t.recordsMilestone(10, 8)), findsOne);
    expect(find.text('2022'), findsOne); // over a year apart: by year
    await tapText(tester, t.byMonth);
    expect(find.text('22-06'), findsOne);
  }, variant: onLinux);

  testWidgets('a record opens its dive', (tester) async {
    await pumpScreen(tester, Scaffold(body: StatsTab(db: db)));
    await tapText(tester, t.recordDeepest);
    expect(find.byType(DiveDetailScreen), findsOne);
    expect(find.text('Medes'), findsWidgets);
    // Deleted meanwhile: the figures are those left.
    db.deleteDives([
      for (final d in db.listDives())
        if (d.place == 'Medes') d.id,
    ]);
    await tapOn(tester, find.byType(BackButton));
    expect(find.text('1h 15m'), findsOne);
  }, variant: onLinux);

  testWidgets('an empty logbook has no records or bars', (tester) async {
    await pumpScreen(tester, Scaffold(body: StatsTab(db: tempLogbook())));
    expect(find.text(t.recordsTitle), findsNothing);
    expect(find.text(t.byYear), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: onLinux);

  testWidgets('a selection counts only its dives and leads to the planner',
      (tester) async {
    final deep = db.listDives().where((d) => d.maxDepth == 30.5).toList();
    await pumpScreen(tester, SelectionStatsScreen(db: db, dives: deep));
    expect(find.text('0h 40m'), findsOne);
    expect(find.text(t.recordsTitle), findsNothing);
    await tapOn(tester, find.byIcon(Icons.calculate_outlined));
    expect(find.byType(PlanDiveScreen), findsOne);
  }, variant: onLinux);
}
