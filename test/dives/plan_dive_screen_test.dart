// The planner recomputes as the fields change (the sums: gas_plan_test).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/plan/screens/plan_dive_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('asks for what is missing, then gives the result',
      (tester) async {
    await pumpScreen(
        tester, PlanDiveScreen(db: db, rmv: 20, avgDepth: 10, avgTime: 30));
    expect(find.text(t.planIncomplete), findsOneWidget);
    await tester.enterText(field(t.planCylLitres), '12');
    await tester.pump();
    expect(find.text('1200 L'), findsOneWidget); // 20 l/min × 2 bar × 30 min
    expect(find.text('100 bar'), findsOneWidget); // 200 - 1200/12
    await tester.enterText(field(t.planTime), '15');
    await tester.pump();
    expect(find.text('600 L'), findsOneWidget);
    expect(find.text('150 bar'), findsOneWidget);
    await tester.enterText(field(t.planTime), '');
    await tester.pump();
    expect(find.text(t.planIncomplete), findsOneWidget);
  });

  testWidgets('a dive type brings its cylinders, and a stage is emptied',
      (tester) async {
    db.createDiveType('Sidemount',
        const [Cylinder(size: 12), Cylinder(size: 12)]);
    await pumpScreen(
        tester, PlanDiveScreen(db: db, rmv: 20, avgDepth: 10, avgTime: 30));
    await tapText(tester, t.diveType);
    await tapText(tester, 'Sidemount');
    expect(field(t.planCylLitres), findsNWidgets(2));
    expect(find.text('150 bar'), findsOneWidget); // shared by both
    expect(find.text(t.planStagesEmpty), findsNothing);
    await tapText(tester, t.cylEmpties);
    expect(find.text(t.planStagesEmpty), findsOneWidget);
    await tapOn(tester, find.byIcon(Icons.close));
    expect(field(t.planCylLitres), findsOneWidget);
    expect(find.text('100 bar'), findsOneWidget);
  });
}
