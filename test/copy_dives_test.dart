// Copying dives between .ddb files, both ways (importing from another logbook
// and exporting a selection), carries everything the dive has. And original
// DiveMate files, without any Pandive table, can be read.
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/dive_metrics.dart';
import 'package:pandive/core/export/ddb_export.dart';
import 'package:pandive/features/settings/logic/import_dives.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'original_ddb.dart';

void main() {
  late Directory tmp;
  late String srcPath;

  setUp(() {
    open.overrideFor(
        OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
    tmp = Directory.systemTemp.createTempSync('pandive_copy');
    srcPath = '${tmp.path}/src.ddb';
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  /// A logbook with one dive that uses every kind of data.
  void createSource() {
    final db = DivemateDb.createEmpty(srcPath);
    db.importDownloaded(
      DownloadedDive(
        fingerprint: 'abcd',
        datetime: DateTime(2025, 6, 1, 10, 30),
        divetimeSec: 50 * 60,
        maxDepth: 41.5,
        gasmixes: const [GasMix(0.21, 0), GasMix(0.5, 0)],
        samples: [
          for (var i = 0; i <= 10; i++)
            DiveSample(i * 60000, i == 0 || i == 10 ? 0 : 20, 18,
                gasIndex: i < 6 ? 0 : 1,
                ceiling: i == 5 ? 6 : 0,
                tts: i == 5 ? 12 : null,
                ndl: i == 5 ? null : 30,
                ppo2: 1.2),
        ],
      ),
      computer: 'Perdix',
    );
    final id = db.listDives().single.id;
    db.updateDive(id, {
      'Surfint': '2:15',
      'Divetype': 'Cave',
      'Divemaster': 'Pau',
      'Weight': 6.5,
      'Rating': 4,
      'Buddy': 'Ana, Luis', // text only, as in old DiveMate dives
    });
    db.setDivePort(id, db.createPort("L'Estartit", lat: 42.05, lon: 3.2));
    db.close();
    // Columns the app doesn't show, but DiveMate does.
    sqlite3.open(srcPath)
      ..execute("UPDATE Logbook SET Boat = 'Reina', Divesuit = 'Dry', "
          "Weather = 'Sunny', VisHor = '20', Deco = 1")
      ..dispose();
  }

  void expectAllCopied(String path) {
    final db = DivemateDb.open(path, readOnly: true);
    addTearDown(db.close);
    final d = db.listDives().single;
    expect(d.date, DateTime(2025, 6, 1, 10, 30));
    expect(d.surfaceInterval, '2:15');
    expect(d.diveType, 'Cave');
    expect(d.diveMaster, 'Pau');
    expect(d.weight, 6.5);
    expect(d.rating, 4);
    expect(d.buddy, 'Ana, Luis');
    expect(d.computer, 'Perdix');
    expect(db.portForDive(d.id)?.name, "L'Estartit");
    expect(db.gasPerSample(d.id), [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1]);
    final p = db.diveProfile(d.id)!;
    expect(p.depths, hasLength(11));
    expect(p.ceiling[5], 6);
    expect(p.tts[5], 12);
    expect(p.ppo2[3], 1.2);
    expect(db.cylinders(d.id).map((c) => c.o2), [21, 50]);
    final raw = sqlite3.open(path);
    final r = raw
        .select('SELECT Boat, Divesuit, Weather, VisHor, Deco FROM Logbook')
        .single;
    raw.dispose();
    expect(r.values, ['Reina', 'Dry', 'Sunny', '20', 1]);
  }

  Future<String> import(String from) async {
    final src = DivemateDb.open(from, readOnly: true);
    final path = '${tmp.path}/mine.ddb';
    final mine = DivemateDb.createEmpty(path);
    final r = await importDivesFromDb(from: src, to: mine);
    expect(r.imported, 1);
    src.close();
    mine.close();
    return path;
  }

  test('importing from another logbook keeps all the dive data', () async {
    createSource();
    expectAllCopied(await import(srcPath));
  });

  test('exporting a selection keeps all the dive data', () async {
    createSource();
    final src = DivemateDb.open(srcPath);
    final out = DivemateDb.createEmpty('${tmp.path}/out.ddb');
    await copyDives(from: src, to: out, dives: src.listDives(), withProfiles: true);
    src.close();
    out.close();
    expectAllCopied('${tmp.path}/out.ddb');
  });

  group('original DiveMate file', () {
    setUp(() {
      createSource();
      stripPandive(srcPath);
    });

    test('its dives can be read without modifying it', () {
      final db = DivemateDb.open(srcPath, readOnly: true);
      addTearDown(db.close);
      final id = db.listDives().single.id;
      expect(db.diveIdsWithTag('cave'), isEmpty);
      expect(db.listTags(), isEmpty);
      expect(db.tagsForDive(id), isEmpty);
      expect(db.effectiveTagsForDive(id), isEmpty);
      expect(db.gasPerSample(id), isNull);
      expect(db.diveSac(id), isNull);
      expect(db.diveAvgTemp(id), isNull);
      expect(db.portForDive(id), isNull);
      expect(db.tripNameForDive(id), isNull);
      expect(db.listDiveTypes(), isEmpty);
      expect(db.diveFingerprint(id), isNull);
      expect(
          DiveMetrics.of(db, db.getDive(id)!, db.diveProfile(id),
              db.cylinders(id)),
          isNotNull);
    });

    test('its dives can be imported', () async {
      final mine = DivemateDb.open(await import(srcPath));
      addTearDown(mine.close);
      final d = mine.listDives().single;
      expect(d.diveType, 'Cave');
      expect(mine.diveProfile(d.id)!.ceiling[5], 6);
    });
  });

  test('trip dates, port uses and tagged dives only count live dives', () {
    final db = DivemateDb.createEmpty(srcPath);
    addTearDown(db.close);
    final kept = db.createDive(dateTime: DateTime(2024, 6, 2, 10));
    final other = db.createDive(dateTime: DateTime(2024, 6, 3, 10));
    final gone = db.createDive(dateTime: DateTime(2020, 1, 1, 10));
    final trip = db.createTrip('Medes');
    final port = db.createPort('Estartit');
    final tag = db.findOrCreateTag('cave');
    for (final id in [kept, other, gone]) {
      db
        ..assignDivesToTrip(trip, [id])
        ..setDivePort(id, port)
        ..addTagToDives(tag, [id]);
    }
    db.deleteDives([gone]);
    final t = db.listTrips().single;
    expect(t.diveCount, 2);
    expect(t.firstDate, DateTime(2024, 6, 2));
    expect(db.listPorts().single.useCount, 3 - 1);
    expect(db.diveIdsWithTag('cave'), {kept, other});
  });

  test('cleaning up unused sites and buddies keeps those still referenced', () {
    final db = DivemateDb.createEmpty(srcPath);
    addTearDown(db.close);
    final site = db.createSite({'Place': 'Medes'});
    final ana = db.findOrCreateBuddy('Ana');
    final id = db.createDive(
        dateTime: DateTime(2024, 6, 2, 10),
        place: 'Medes',
        placeId: site,
        buddy: 'Ana',
        buddyIds: '$ana');
    final trip = db.createTrip('Medes');
    db.setTripBuddies(trip, [db.findOrCreateBuddy('Luis')]);
    db
      ..createSite({'Place': 'Unused'})
      ..findOrCreateBuddy('Unused')
      ..deleteDives([id]); // in the trash: it can still be restored
    expect(db.purgeUnusedSites(), 1);
    expect(db.purgeUnusedBuddies(), 1);
    db.restoreDives([id]);
    expect(db.getSite(site)?.name, 'Medes');
    expect(db.diveBuddies(id).single.name, 'Ana');
    expect(db.tripBuddies(trip).single.name, 'Luis');
  });
}
