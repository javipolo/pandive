import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/trips/screens/trips_screen.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  Future<void> open(WidgetTester tester) async => pumpScreen(
      tester, TripsScreen(db: db, settings: await testSettings()));

  testWidgets('create, rename and delete, which keeps the dives',
      (tester) async {
    await open(tester);
    expect(find.text('No trips yet'), findsOneWidget);
    await tapText(tester, 'New trip');
    await tester.enterText(find.byType(TextField), 'Egypt');
    await tapText(tester, 'Save');
    expect(find.text('Egypt'), findsOneWidget);

    await tapOn(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, 'Rename');
    await tester.enterText(find.byType(TextField), 'Red Sea');
    await tapText(tester, 'Save');
    expect(db.listTrips().single.name, 'Red Sea');

    db.assignDivesToTrip(
        db.listTrips().single.id, [newDive(db, DateTime(2024, 1, 1))]);
    await tapOn(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, 'Delete');
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(db.listTrips(), isEmpty);
    expect(db.listDives(), hasLength(1));
  });

  testWidgets('trips go under their year, in either order', (tester) async {
    for (final (name, year) in [('Egypt', 2022), ('Malta', 2024)]) {
      final trip = db.createTrip(name);
      db.assignDivesToTrip(trip, [
        newDive(db, DateTime(year, 3, 1, 10)),
        newDive(db, DateTime(year, 3, 4, 10)),
      ]);
    }
    await open(tester);
    expect(find.text('01/03/2024 – 04/03/2024 · 2 dives'), findsOneWidget);
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect([y('2024'), y('Malta'), y('2022'), y('Egypt')], isSorted);
    await tapOn(tester, find.byIcon(Icons.arrow_downward));
    expect([y('2022'), y('Egypt'), y('2024'), y('Malta')], isSorted);
  });

  testWidgets('a trip opens with its dives', (tester) async {
    db.assignDivesToTrip(db.createTrip('Malta'),
        [newDive(db, DateTime(2024, 3, 1), place: 'Blue Hole')]);
    newDive(db, DateTime(2024, 3, 2), place: 'Medes');
    await open(tester);
    await tapText(tester, 'Malta');
    await tapOn(tester, find.byIcon(Icons.scuba_diving));
    expect(find.text('Blue Hole'), findsOneWidget);
    expect(find.text('Medes'), findsNothing);
  });
}

final isSorted = predicate<List<double>>((l) {
  for (var i = 1; i < l.length; i++) {
    if (l[i] < l[i - 1]) return false;
  }
  return true;
}, 'is sorted');
