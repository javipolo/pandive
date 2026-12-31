// Buddies, trips and sites: linking, merging, cleaning up, site import/export
// and exporting trips.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/import/logic/import_dives.dart';
import 'package:pandive/features/sites/logic/site_import.dart';
import 'package:pandive/features/sites/logic/export_sites.dart';
import 'package:pandive/features/trips/logic/export_trip.dart';

import '../support/temp_logbook.dart';

void main() {
  late Directory tmp;
  late DivemateDb db;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pandive_bts');
    db = tempLogbook();
    for (final (day, buddies) in const [
      (1, ['Ana']),
      (2, ['Luis']),
      (3, ['Marta', 'Luis']),
      (4, <String>[]),
    ]) {
      db.importExternalDive(ExternalDive(when: DateTime(2024, 1, day, 10),
        place: 'Site $day',
        buddies: buddies,
        maxDepth: 20.0 + day,
        durationMin: 10,
        samples: [
          for (var i = 0; i <= 10; i++)
            DiveSample(i * 60000, i == 0 || i == 10 ? 0 : 20.0 + day, 18),
        ],
        cylinders: const [Cylinder(size: 12)]));
    }
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  // Unique name: must not already exist as a buddy in the real DB.
  const name = 'ZZZ Test Backfill Buddy';
  int divesOf(String n) {
    final m = db.listBuddies().where((b) => b.name == n);
    return m.isEmpty ? 0 : m.first.diveCount;
  }

  test('adding or renaming a buddy keeps the ones written only as text', () {
    final id = db.listDives().first.id; // no buddies
    db.updateDive(id, {'Buddy': 'Pepe, Rosa'});
    db.addDiveBuddies(id, ['Ana', 'rosa']);
    expect(db.getDive(id)!.buddy, 'Ana, rosa, Pepe');
    final ana = db.listBuddies().firstWhere((b) => b.name == 'Ana');
    db.renameBuddy(ana.id, 'Ana María');
    expect(db.getDive(id)!.buddy, 'Ana María, rosa, Pepe');
  });

  test('finding a port again keeps its name as written', () {
    final id = db.createPort("L'Estartit");
    expect(db.findOrCreatePort("L'ESTARTIT", lat: 42, lon: 3), id);
    final port = db.getPort(id)!;
    expect(port.name, "L'Estartit");
    expect((port.lat, port.lon), (42, 3));
  });

  test('backfill links a text-only buddy and is idempotent', () {
    // Sets up the state: a dive with Buddy text but no BuddyIDs
    // (like those imported from DiveMate), self-contained (doesn't depend on the
    // current DB state, which may already be linked).
    final diveId = db.listDives().first.id;
    db.updateDive(diveId, {'Buddy': name, 'BuddyIDs': ''});
    expect(divesOf(name), 0); // no linked Buddy row yet

    final updated = db.backfillBuddyIds();
    expect(updated, greaterThan(0));
    expect(divesOf(name), greaterThan(0)); // now linked and counted
    expect(db.backfillBuddyIds(), 0); // idempotente
  });

  test('personalRecords: the deepest agrees with computeStats', () {
    final r = db.personalRecords();
    final s = db.computeStats();
    if (s.maxDepth != null) {
      expect(r.deepest, isNotNull);
      expect(r.deepest!.value, closeTo(s.maxDepth!, 0.01));
      expect(r.deepest!.diveId, greaterThan(0));
    }
    if (s.decoDives > 0 && (s.maxTts ?? 0) > 0) {
      expect(r.highestTts, isNotNull);
      expect(r.highestTts!.value, closeTo(s.maxTts!.toDouble(), 0.01));
    }
  });

  test('createSite stores Lat/Lon and listSites returns them', () {
    final id = db.createSite(
        SiteDraft(name: 'ZZZ Map Test', lat: 41.123456, lon: 2.654321));
    final site = db.listSites().firstWhere((s) => s.id == id);
    expect(site.hasCoords, isTrue);
    expect(site.lat, closeTo(41.123456, 1e-5));
    expect(site.lon, closeTo(2.654321, 1e-5));
  });

  test('trips: create, assign dives and buddies, list and delete', () {
    final dives = db.listDives().take(2).map((d) => d.id).toList();
    expect(dives.length, 2);
    final tripId = db.createTrip('ZZZ Trip Test');
    db.assignDivesToTrip(tripId, dives);

    final trip = db.listTrips().firstWhere((t) => t.id == tripId);
    expect(trip.diveCount, 2);
    expect(db.listDivesByTrip(tripId).length, 2);

    final buddyId = db.listBuddies().first.id;
    db.setTripBuddies(tripId, [buddyId]);
    expect(db.tripBuddies(tripId).map((b) => b.id), contains(buddyId));

    db.deleteTrip(tripId);
    expect(db.listTrips().any((t) => t.id == tripId), isFalse);
    // The dives still exist (they are only unassigned).
    expect(db.listDives().where((d) => dives.contains(d.id)).length, 2);
  });

  test('planSiteImport: add nuevos, modify difiere, null/igual no listan', () {
    final ex = db.createSite(SiteDraft(
      name: 'ZZZ Plan Exist',
      country: 'Egypt',
      region: 'Old',
      lat: 1.0,
      lon: 2.0,
    ));
    const json = '''[
      {"name":"ZZZ Plan New","region":"R","country":"Spain","coordinates":{"latitude":5.5,"longitude":6.6}},
      {"name":"ZZZ Plan Exist","region":null,"country":"Egypt","coordinates":{"latitude":9.9,"longitude":2.0}}
    ]''';
    final plan = planSiteImport(db, json).sites;
    final add = plan.firstWhere((p) => p.name == 'ZZZ Plan New');
    expect(add.action, SiteImportAction.add);
    final mod = plan.firstWhere((p) => p.name == 'ZZZ Plan Exist');
    expect(mod.action, SiteImportAction.modify);
    expect(mod.existingId, ex);
    // null region doesn't touch; same Lon doesn't change; only Lat differs.
    expect(mod.changed, [SiteField.latitude]);
  });

  test('planSiteImport: a site without changes is not listed', () {
    db.createSite(SiteDraft(
      name: 'ZZZ Plan Same',
      country: 'Egypt',
      lat: 3.0,
      lon: 4.0,
    ));
    const json =
        '[{"name":"ZZZ Plan Same","region":null,"country":"Egypt","coordinates":{"latitude":3.0,"longitude":4.0}}]';
    final plan = planSiteImport(db, json).sites;
    expect(plan.any((p) => p.name == 'ZZZ Plan Same'), isFalse);
  });

  test('applySiteImport: add creates, modify overwrites only with non-null values', () {
    final ex = db.createSite(SiteDraft(
      name: 'ZZZ Apply Exist',
      country: 'Egypt',
      region: 'KeepMe',
      lat: 1.0,
    ));
    const json = '''[
      {"name":"ZZZ Apply New","region":null,"country":"Spain","coordinates":{"latitude":7.7,"longitude":8.8}},
      {"name":"ZZZ Apply Exist","region":null,"country":"Egypt","coordinates":{"latitude":5.5,"longitude":6.6}}
    ]''';
    final n = applySiteImport(db, planSiteImport(db, json).sites);
    expect(n, 2);
    final created = db.listSites().firstWhere((s) => s.name == 'ZZZ Apply New');
    expect(created.lat, closeTo(7.7, 1e-4));
    expect(created.country, 'Spain');
    final after = db.getSite(ex)!;
    expect(after.lat, closeTo(5.5, 1e-4)); // pisado
    expect(after.region, 'KeepMe'); // null didn't overwrite
  });

  test('a sites file that is wrong in part says how much was left out', () {
    final plan = planSiteImport(
        db, '[{"name": 7}, "x", {"name": "ZZZ Odd", "country": 3}]');
    expect(plan.unreadable, 2);
    expect(plan.sites.single.name, 'ZZZ Odd');
    expect(() => planSiteImport(db, '{"name": "x"}'), throwsFormatException);
  });

  test('sitesToJson: roundtrip no genera cambios', () {
    final id = db.createSite(SiteDraft(
      name: 'ZZZ Round Trip',
      country: 'Malta',
      region: 'Gozo',
      lat: 36.0,
      lon: 14.0,
    ));
    final site = db.listSites().firstWhere((s) => s.id == id);
    final plan = planSiteImport(db, sitesToJson([site])).sites;
    expect(plan.any((p) => p.name == 'ZZZ Round Trip'), isFalse);
  });

  test('findOrCreateSite fills missing coordinates and never overwrites them', () {
    final id = db.createSite(SiteDraft(name: 'ZZZ Enrich Site', country: 'X'));
    final again =
        db.findOrCreateSite('ZZZ Enrich Site', country: 'X', lat: 10, lon: 20);
    expect(again, id); // same site
    expect(db.getSite(id)!.lat, closeTo(10, 1e-4)); // coords rellenadas
    db.findOrCreateSite('ZZZ Enrich Site', country: 'X', lat: 99, lon: 99);
    expect(db.getSite(id)!.lat, closeTo(10, 1e-4)); // not overwritten
  });

  test('purgeUnusedSites deletes only the sites without dives', () {
    final empty = db.createSite(SiteDraft(name: 'ZZZ Purge Empty'));
    final before = db.listSites().length;
    final n = db.purgeUnusedSites();
    expect(n, greaterThan(0));
    expect(db.getSite(empty), isNull);
    expect(db.listSites().length, before - n);
    expect(db.listSites().every((s) => s.diveCount > 0), isTrue);
  });

  test('site tags: inherited by its dives, following later changes', () {
    final site = db.createSite(SiteDraft(name: 'ZZZ Tag Site'));
    final tagId = db.findOrCreateTag('ZZZ sitetag');
    final diveId = db.listDives().first.id;
    db.updateDive(diveId, {'PlaceID': site});

    // No tag on the site: doesn't show up.
    expect(db.effectiveTagsForDive(diveId).any((t) => t.id == tagId), isFalse);

    // Assign a tag to the site -> shows up on the dive (effective), not in its own.
    db.setSiteTags(site, [tagId]);
    expect(db.siteTags(site).map((t) => t.id), [tagId]);
    // listSites exposes the tags (to search the site list).
    expect(db.listSites().firstWhere((s) => s.id == site).tags,
        contains('ZZZ sitetag'));
    expect(db.effectiveTagsForDive(diveId).any((t) => t.id == tagId), isTrue);
    expect(db.diveTags(diveId).any((t) => t.id == tagId), isFalse);
    expect(db.listDivesByTag(tagId).any((d) => d.id == diveId), isTrue);

    // Remove from the site -> disappears instantly (dynamic).
    db.setSiteTags(site, []);
    expect(db.effectiveTagsForDive(diveId).any((t) => t.id == tagId), isFalse);
    expect(db.listDivesByTag(tagId).any((d) => d.id == diveId), isFalse);
  });

  test('diveIdsWithTag includes dives tagged through their site; deleteTag cleans up', () {
    final site = db.createSite(SiteDraft(name: 'ZZZ Cave Site'));
    final tagId = db.findOrCreateTag('ZZZ cavez');
    final diveId = db.listDives().first.id;
    db.updateDive(diveId, {'PlaceID': site});
    db.setSiteTags(site, [tagId]);
    expect(db.diveIdsWithTag('ZZZ cavez').contains(diveId), isTrue);

    db.deleteTag(tagId);
    expect(db.siteTags(site), isEmpty);
    expect(db.diveIdsWithTag('ZZZ cavez'), isEmpty);
  });

  test('trip export: file name, and a .ddb with the trip, its dives and buddies',
      () async {
    final dives = db.listDives().take(2).map((d) => d.id).toList();
    final tripId = db.createTrip('Egipto 2024');
    db.assignDivesToTrip(tripId, dives);
    db.setTripBuddies(tripId, [db.listBuddies().first.id]);
    final trip = db.listTrips().firstWhere((t) => t.id == tripId);

    final base = tripsFileBase([trip]);
    expect(base, contains('Egipto 2024'));
    expect(base, endsWith('PanDive'));

    final outPath = '${tmp.path}/out_trip.ddb';
    final out = DivemateDb.createEmpty(outPath);
    await copyTrip(from: db, to: out, trip: trip);
    out.close();

    final r = DivemateDb.open(outPath);
    final trips = r.listTrips();
    expect(trips.length, 1);
    expect(trips.first.name, 'Egipto 2024');
    expect(r.listDivesByTrip(trips.first.id).length, 2);
    expect(r.tripBuddies(trips.first.id).length, 1);
    r.close();
  });

  test('importDivesFromDb copies dives from another ddb, skipping the same date and time', () async {
    final src = DivemateDb.createEmpty('${tmp.path}/src.ddb');
    src.importExternalDive(ExternalDive(when: DateTime(2099, 1, 1, 10),
        place: 'ZZZ Src A',
        buddies: ['ZZZ SrcBuddy']));
    src.importExternalDive(ExternalDive(when: DateTime(2099, 1, 2, 10), place: 'ZZZ Src B'));

    src.importExternalDive(ExternalDive(when: DateTime(2099, 1, 3, 10), place: 'ZZZ Src C'));
    final c = src.listDives().firstWhere((d) => d.date!.day == 3).id;
    final plan = planDdbImport(from: src, to: db);
    expect(plan.where((e) => e.duplicate), isEmpty);

    // Only the selected ones (all but C).
    final only = {for (final e in plan) if (e.key != c) e.key};
    final r1 = await importDivesFromDb(from: src, to: db, only: only);
    expect(r1.imported, 2);
    expect(r1.notSelected, 1);
    expect(r1.duplicates, 0);
    expect(r1.newBuddies, 1);
    expect(r1.newSites, 2);

    // Already imported ones show up as duplicates and are ignored.
    expect(planDdbImport(from: src, to: db).where((e) => e.duplicate).length, 2);
    final r2 = await importDivesFromDb(from: src, to: db);
    expect(r2.imported, 1); // only C
    expect(r2.duplicates, 2);
    src.close();

    expect(db.listDives().where((d) => d.date?.year == 2099).length, 3);
  });

  test('trip export: profiles only with withProfiles', () async {
    final d = db.listDives().firstWhere(
        (d) => db.diveProfile(d.id) != null && db.diveTanks(d.id).isNotEmpty);
    final tid = db.createTrip('ZZZ Perfiles');
    db.assignDivesToTrip(tid, [d.id]);
    final trip = db.listTrips().firstWhere((t) => t.id == tid);

    Future<DivemateDb> export(bool profiles, String name) async {
      final out = DivemateDb.createEmpty('${tmp.path}/$name.ddb');
      await copyTrip(from: db, to: out, trip: trip, withProfiles: profiles);
      out.close();
      return DivemateDb.open('${tmp.path}/$name.ddb');
    }

    final plain = await export(false, 'plain');
    final pd = plain.listDives().single;
    expect(plain.diveProfile(pd.id), isNull);
    expect(plain.diveTanks(pd.id).length, db.diveTanks(d.id).length);
    plain.close();

    final full = await export(true, 'full');
    final fd = full.listDives().single;
    expect(full.diveProfile(fd.id)!.depths.length,
        db.diveProfile(d.id)!.depths.length);
    full.close();
  });

  test('export of several trips: name, and a ddb with all of them', () async {
    final dives = db.listDives().map((d) => d.id).toList();
    final t1 = db.createTrip('Viaje Uno');
    final t2 = db.createTrip('Viaje Dos');
    db.assignDivesToTrip(t1, [dives[0]]);
    db.assignDivesToTrip(t2, [dives[1]]);
    final trips = [
      db.listTrips().firstWhere((t) => t.id == t1),
      db.listTrips().firstWhere((t) => t.id == t2),
    ];

    final base = tripsFileBase(trips);
    expect(base, endsWith('PanDive'));
    expect(base, contains('Viaje Uno'));

    final out = DivemateDb.createEmpty('${tmp.path}/multi.ddb');
    for (final tr in trips) {
      await copyTrip(from: db, to: out, trip: tr);
    }
    out.close();
    final r = DivemateDb.open('${tmp.path}/multi.ddb');
    expect(r.listTrips().length, 2);
    r.close();
  });

  test('mergeBuddies reassigns the dives and deletes the merged ones', () {
    db.backfillBuddyIds();
    final withDives =
        db.listBuddies().where((b) => b.diveCount > 0).toList();
    expect(withDives.length, greaterThanOrEqualTo(2));
    final keep = withDives[0];
    final gone = withDives[1];
    final maxExpected = keep.diveCount + gone.diveCount; // cap (no overlap)

    db.mergeBuddies(keep.id, [gone.id]);

    final after = db.listBuddies();
    expect(after.any((b) => b.id == gone.id), isFalse); // merged one deleted
    final keepAfter = after.firstWhere((b) => b.id == keep.id);
    expect(keepAfter.diveCount, greaterThan(keep.diveCount)); // gained dives
    expect(keepAfter.diveCount, lessThanOrEqualTo(maxExpected));
  });
}
