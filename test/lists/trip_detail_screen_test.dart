// One trip: its ports, its buddies and where it leads.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/stats/screens/selection_stats_screen.dart';
import 'package:pandive/features/trips/screens/trip_detail_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  late int trip, dive;
  setUp(() {
    db = tempLogbook();
    trip = db.createTrip('Malta');
    dive = newDive(db, DateTime(2024, 3, 1, 10), durationMin: 40);
    db.assignDivesToTrip(trip, [dive]);
  });

  Future<void> open(WidgetTester tester) async {
    final settings = (await tester.runAsync(testSettings))!;
    await pumpScreen(
        tester,
        TripDetailScreen(
            key: UniqueKey(),
            db: db,
            settings: settings,
            trip: db.listTrips().single));
  }

  bool sameTicked(WidgetTester tester) =>
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value!;

  testWidgets('takes the buddies from its dives, or picked ones',
      (tester) async {
    db.addDiveBuddies(dive, ['Ana']);
    db.findOrCreateBuddy('Marta');
    await open(tester);
    expect(find.text(t.noBuddies), findsOne);
    await tapText(tester, t.tripBuddiesFromDives);
    expect([for (final b in db.tripBuddies(trip)) b.name], ['Ana']);
    await tapOn(tester, find.byIcon(Icons.edit));
    await tapText(tester, 'Ana');
    await tapText(tester, 'Marta');
    await tapText(tester, t.confirm);
    expect([for (final b in db.tripBuddies(trip)) b.name], ['Marta']);
    expect(find.widgetWithText(Chip, 'Marta'), findsOne);
  }, variant: onLinux);

  testWidgets('arrives where it left from unless told otherwise',
      (tester) async {
    final roses = db.createPort('Roses');
    await open(tester);
    expect(sameTicked(tester), true);
    await tapText(tester, t.departurePortNone);
    await tapText(tester, 'Roses');
    expect(db.tripPorts(trip).arrival?.id, roses);
    await tapText(tester, t.arrivalSameAsDeparture);
    expect(db.tripPorts(trip).departure?.id, roses);
    expect(db.tripPorts(trip).arrival, isNull);
    await open(tester); // and it reopens as it was left
    expect(sameTicked(tester), false);
    expect(find.text(t.arrivalPortNone), findsOne);
  }, variant: onLinux);

  testWidgets('without any place on the map it says so', (tester) async {
    await open(tester);
    await tapText(tester, t.viewOnMap);
    expect(find.text(t.noLocatedSites), findsOne);
  }, variant: onLinux);

  testWidgets('leads to the statistics of its dives', (tester) async {
    newDive(db, DateTime(2024, 5, 1, 10), durationMin: 60); // not in the trip
    await open(tester);
    await tapText(tester, t.navStats);
    expect(find.byType(SelectionStatsScreen), findsOne);
    expect(find.text('0h 40m'), findsOne);
  }, variant: onLinux);
}
