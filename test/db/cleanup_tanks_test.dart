// purgeBlankTanks: deletes only cylinders that carry nothing, never the gas.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/new_dive.dart';

void main() {
  late Directory tmp;
  late String path;
  late DivemateDb db;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pandive_cleanup');
    path = '${tmp.path}/a.ddb';
    DivemateDb.createEmpty(path).close();
    db = DivemateDb.open(path);
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  const blank = Cylinder(o2: 21);
  const real = Cylinder(size: 15, pressureStart: 200, pressureEnd: 70, o2: 32);

  int dive(int day, List<Cylinder> tanks) {
    final id = newDive(db, DateTime(2024, 1, day, 10));
    db.setDiveTanks(id, tanks);
    return id;
  }

  test('deletes the empty cylinder next to one with data', () {
    final id = dive(1, [real, blank, const Cylinder()]);
    expect(db.purgeBlankTanks(), 2);
    expect(db.diveTanks(id).map((c) => c.size), [15]);
  });

  test('keeps cylinders with only a mix, and dives with no other cylinder', () {
    final mixOnly = dive(1, [real, const Cylinder(o2: 50)]);
    final onlyBlank = dive(2, [blank]);
    final onlyMix = dive(3, [const Cylinder(o2: 32)]);
    final trimix = dive(4, [real, const Cylinder(o2: 21, he: 35)]);
    expect(db.purgeBlankTanks(), 0);
    expect(db.diveTanks(mixOnly).length, 2);
    expect(db.diveTanks(onlyBlank).length, 1);
    expect(db.diveTanks(onlyMix).single.o2, 32);
    expect(db.diveTanks(trimix).length, 2);
  });

  test('does not shift the per-sample gas indexes', () {
    final id = dive(1, [blank, real, blank]);
    db.close();
    final raw = sqlite3.open(path);
    raw.execute('CREATE TABLE IF NOT EXISTS PandiveGas '
        '(DiveId INTEGER PRIMARY KEY, Json TEXT)');
    raw.execute('INSERT INTO PandiveGas VALUES (?, ?)', [id, '[0,1,1,null]']);
    raw.close();
    db = DivemateDb.open(path);
    // the blank at index 0 sits before a referenced tank: kept; the last goes
    expect(db.purgeBlankTanks(), 1);
    expect(db.diveTanks(id).length, 2);
    expect(db.diveTanks(id)[1].size, 15);
  });

  test("leaves other divers' cylinders alone", () {
    dive(1, [real, blank]);
    dive(2, [real]);
    final theirs = dive(3, [real, blank]);
    db.close();
    sqlite3.open(path)
      ..execute('UPDATE Logbook SET DiverID = 99 WHERE ID = $theirs')
      ..close();
    db = DivemateDb.open(path);
    expect(db.purgeBlankTanks(), 1);
    expect(db.diveTanks(theirs), hasLength(2));
  });
}
