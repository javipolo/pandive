// The data layer on logbooks created by the test itself.

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/import/logic/ddb_fill.dart';

import '../support/new_dive.dart';
import '../support/temp_logbook.dart';

void main() {
  test('createEmpty creates a valid, empty database', () {
    final w = tempLogbook();
    expect(w.listDives().length, 0);
    expect(w.nextDiveNumber(), 1);
    // can be imported into it
    final ok = w.importDownloaded(
      const DownloadedDive(
        fingerprint: 'x',
        samples: [DiveSample(0, 3, 21), DiveSample(10000, 5, 21)],
      ),
    );
    expect(ok, isTrue);
    expect(w.listDives().length, 1);
    // fingerprint lives in the DB: new => empty; roundtrip
    expect(w.fingerprintFor('AA:BB'), isNull);
    w.setFingerprintFor('AA:BB', 'cafe');
    expect(w.fingerprintFor('AA:BB'), 'cafe');
  });

  test('fill from another .ddb: pairs by date (±1 h), copies the site and adds the buddy', () async {
    final src = tempLogbook(), mine = tempLogbook();
    final dt = DateTime(2024, 6, 1, 10, 0);
    final sid = newDive(src, dt, place: 'Cova Negra', country: 'ES');
    src.addDiveBuddies(sid, ['Javi']);
    newDive(src, dt.add(const Duration(minutes: 50)), place: 'Further');
    final id = newDive(mine, dt.add(const Duration(minutes: 5)));
    newDive(mine, dt.add(const Duration(hours: 3))); // outside the window
    final r = await matchDives(target: mine, source: src);
    expect(r.dives.map((d) => d.id), [id]);
    expect(r.matches[id]!.place, 'Cova Negra');
    expect(await applyDdbFill(mine,
        matches: r.matches, selected: {id}, buddy: 'Ana'), 1);
    final d = mine.getDive(id)!;
    expect(d.place, 'Cova Negra');
    final buds = mine.diveBuddies(id).map((b) => b.name).toSet();
    // Only the chosen buddy; the source's aren't copied (avoids self-buddy).
    expect(buds.contains('Ana'), isTrue);
    expect(buds.contains('Javi'), isFalse);
  });

  test('purgeDives clears the cylinders (a reused ID must not inherit them)', () {
    final w = tempLogbook();
    final id = newDive(w, DateTime(2024, 8, 1, 10));
    w.setDiveTanks(id, [const Cylinder(size: 24, o2: 31, pressureStart: 110)]);
    expect(w.diveTanks(id).length, 1);
    w.purgeDives([id]);
    expect(w.diveTanks(id).length, 0);
  });

  test('purgeDives deletes for good and allows importing again', () {
    final w = tempLogbook();
    final dt = DateTime(2024, 7, 1, 9, 0);
    final id = newDive(w, dt, place: 'X');
    w.deleteDives([id]); // Status=2
    expect(w.listDeletedDives().length, 1);
    expect(w.hasDiveAt(dt), isFalse); // deleted doesn't count for dedupe
    w.purgeDives([id]);
    expect(w.listDeletedDives().length, 0);
    expect(w.getDive(id), isNull);
  });

  test('mergeDives: adds the times, joins the cylinders, deletes the rest', () {
    final w = tempLogbook();
    w.importDownloaded(DownloadedDive(
      fingerprint: 'a',
      datetime: DateTime(2031, 5, 1, 10, 0),
      divetimeSec: 60,
      maxDepth: 10,
      gasmixes: const [GasMix(0.32, 0)],
      samples: const [DiveSample(0, 5, 20), DiveSample(10000, 10, 20)],
    ));
    w.importDownloaded(DownloadedDive(
      fingerprint: 'b',
      datetime: DateTime(2031, 5, 1, 10, 3), // hueco 2 min
      divetimeSec: 60,
      maxDepth: 18,
      gasmixes: const [GasMix(0.21, 0)],
      samples: const [DiveSample(0, 8, 19), DiveSample(10000, 18, 19)],
    ));
    final a = w.listDives().firstWhere((d) => d.date == DateTime(2031, 5, 1, 10, 0));
    final b = w.listDives().firstWhere((d) => d.date == DateTime(2031, 5, 1, 10, 3));

    // gap (2 min) larger than the limit => exception, nothing changes
    expect(() => w.mergeDives([a.id, b.id], maxGapMin: 1),
        throwsA(isA<MergeTooFarException>()));
    expect(w.listDives().length, 2);

    final id = w.mergeDives([a.id, b.id], maxGapMin: 15);
    expect(id, a.id); // keeps the oldest
    expect(w.listDives().length, 1); // the other one is deleted (Status=2)

    final merged = w.getDive(id)!;
    expect(merged.durationMin, closeTo(2, 0.01)); // 1 + 1 min
    expect(merged.maxDepth, 18); // max of both
    expect(w.diveTanks(id), hasLength(2)); // union of cylinders

    final p = w.diveProfile(id)!;
    expect(p.depths.first, 5.0); // starts with the first dive
    expect(p.depths.last, 18.0); // ends with the second
    expect(p.depths.length, greaterThan(4)); // with a surface gap
  });

  test('listDives also searches by linked buddy (BuddyIDs)', () {
    final w = tempLogbook();
    final bid = w.findOrCreateBuddy('Marina');
    newDive(w, DateTime(2030, 6, 1, 10, 0), buddyIds: '$bid');
    newDive(w, DateTime(2030, 6, 2, 10, 0)); // no buddy
    expect(w.listDives(search: 'mari'), hasLength(1));
    expect(w.listDives(search: 'nadie'), isEmpty);
  });

  test('computeStats(ids:) adds up a selection', () {
    final w = tempLogbook();
    newDive(w, DateTime(2029, 1, 1, 10, 0),
        maxDepth: 20,
        avgDepth: 12,
        durationMin: 40,
        waterTemp: 18);
    newDive(w, DateTime(2030, 1, 1, 10, 0),
        maxDepth: 30,
        avgDepth: 15,
        durationMin: 60,
        waterTemp: 22);
    final s = w.computeStats(ids: [for (final d in w.listDives()) d.id]);
    expect(s.totalDives, 2);
    expect(s.totalMinutes, 100);
    expect(s.maxDepth, 30);
    expect(s.avgDepth, closeTo(13.5, 0.01));
    expect(s.avgWaterTemp, closeTo(20, 0.01));
    expect(s.divesPerYear, {2029: 1, 2030: 1});
  });

  test('saving cylinders stores the SAC in PandiveSac', () {
    final w = tempLogbook();
    final id = newDive(w, DateTime(2030, 9, 1, 10, 0),
        durationMin: 40,
        avgDepth: 15);
    w.setDiveTanks(id, const [
      Cylinder(size: 12, pressureStart: 200, pressureEnd: 50),
    ]);
    // litros = (200-50)*12 = 1800 ; ata = 15/10+1 = 2.5 ; 1800/(40*2.5)=18
    expect(w.diveRmv(id), closeTo(18, 0.01));
  });

  test('updateDive refuses a column that is not editable', () {
    final db = tempLogbook();
    final id = newDive(db, DateTime(2024, 1, 1, 10));
    expect(() => db.updateDive(id, {'Comments': 'x', 'DiverID': 7}),
        throwsArgumentError);
    expect(db.getDive(id)!.comments, isNull);
  });

  test('columns with text or decimals where a whole number goes are read', () {
    final db = tempLogbook();
    final id = newDive(db, DateTime(2024, 1, 1, 10));
    db.updateDive(id, {'PlaceID': '', 'Rating': 3.6});
    final d = db.getDive(id)!;
    expect(d.placeId, isNull);
    expect(d.rating, 4);
  });
}
