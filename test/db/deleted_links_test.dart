// SQLite gives the ID of the last deleted row to the next one: what is created
// after deleting a site or a buddy must not take over their dives.
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';

import '../support/new_dive.dart';
import '../support/temp_logbook.dart';

void main() {
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  test('a new site does not inherit the dives and tags of a deleted one', () {
    final old = db.findOrCreateSite('Medes', country: 'Spain');
    db.findOrCreateTag('cave');
    db.setSiteTags(old, db.listTags().map((t) => t.id));
    final dive = newDive(db, DateTime(2024),
        place: 'Medes', country: 'Spain', placeId: old);
    db.deleteSite(old);
    expect(db.getDive(dive)!.placeId, isNull);
    expect(db.getDive(dive)!.place, 'Medes'); // the name stays

    final site = db.findOrCreateSite('Blue Hole', country: 'Malta');
    expect(site, old, reason: 'the case under test needs the ID reused');
    expect(db.listDivesBySite(site), isEmpty);
    expect(db.siteTags(site), isEmpty);
  });

  test('nor one created over links left by an older version', () {
    final dive = newDive(db, DateTime(2024), place: 'Medes', placeId: 1);
    final other = newDive(db, DateTime(2025), buddy: 'Ana', buddyIds: '1');
    expect(db.findOrCreateSite('Blue Hole'), 1);
    expect(db.getDive(dive)!.placeId, isNull);
    expect(db.findOrCreateBuddy('Bob'), 1);
    expect(db.diveBuddies(other), isEmpty);
    expect(db.getDive(other)!.buddy, 'Ana');
  });

  test('a new buddy does not inherit dives or trips of a deleted one', () {
    final luis = db.findOrCreateBuddy('Luis');
    final ana = db.findOrCreateBuddy('Ana');
    final dive = newDive(db, DateTime(2024),
        buddy: 'Luis, Ana', buddyIds: '$luis,$ana');
    final trip = db.createTrip('Malta');
    db.setTripBuddies(trip, [luis, ana]);
    db.deleteBuddy(ana);
    expect([for (final b in db.diveBuddies(dive)) b.name], ['Luis']);
    expect(db.getDive(dive)!.buddy, 'Luis, Ana');

    final bob = db.findOrCreateBuddy('Bob');
    expect(bob, ana, reason: 'the case under test needs the ID reused');
    expect(db.listDivesByBuddy(bob), isEmpty);
    expect([for (final b in db.tripBuddies(trip)) b.name], ['Luis']);
  });

  test('merged buddies stay in their trips, once', () {
    final keep = db.findOrCreateBuddy('Ana');
    final dup = db.findOrCreateBuddy('Anna');
    final both = db.createTrip('Malta'), onlyDup = db.createTrip('Egypt');
    db.setTripBuddies(both, [keep, dup]);
    db.setTripBuddies(onlyDup, [dup]);
    db.mergeBuddies(keep, [dup]);
    for (final trip in [both, onlyDup]) {
      expect([for (final b in db.tripBuddies(trip)) b.id], [keep]);
    }
  });

  test('names that differ only in the case of an accented letter are one', () {
    final db = tempLogbook();
    expect(db.findOrCreateBuddy('ÒSCAR'), db.findOrCreateBuddy('Òscar'));
    expect(db.findOrCreateTag('CUEVA ÑU'), db.findOrCreateTag('cueva ñu'));
    expect(db.findOrCreateSite('ILLA ÀGUILA'), db.findOrCreateSite('Illa Àguila'));
    final dive = newDive(db, DateTime(2024));
    db.addTagToDives(db.findOrCreateTag('Ñu'), [dive]);
    expect(db.diveIdsWithTag('ñu'), {dive});
  });
}
