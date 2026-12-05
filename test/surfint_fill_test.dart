// Tool "Fill surface intervals": plans only dives without Surfint that have
// a previous dive, and writes DiveMate's "H:MM" for the ticked ones.
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/settings/logic/surfint_fill.dart';
import 'package:sqlite3/open.dart';

void main() {
  late Directory tmp;
  late DivemateDb db;

  setUp(() {
    open.overrideFor(
        OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
    tmp = Directory.systemTemp.createTempSync('pandive_surfint');
    DivemateDb.createEmpty('${tmp.path}/a.ddb').close();
    db = DivemateDb.open('${tmp.path}/a.ddb');
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  test('plans dives without Surfint after a previous one; applies H:MM', () {
    final a = db.createDive(dateTime: DateTime(2024, 1, 1, 10), durationMin: 50);
    final b = db.createDive(dateTime: DateTime(2024, 1, 1, 13), durationMin: 45);
    final c = db.createDive(dateTime: DateTime(2024, 1, 3, 9), durationMin: 60);
    final d = db.createDive(dateTime: DateTime(2024, 1, 4, 9), durationMin: 60);
    db.updateDive(c, {'Surfint': '43:15'}); // already has one: left alone

    final plan = planSurfintFill(db);
    expect([for (final e in plan) e.dive.id], [d, b]); // most recent first
    expect(plan.last.minutes, 2 * 60 + 10); // 10:50 -> 13:00
    expect(plan.first.minutes, 23 * 60); // 10:00 -> 09:00 next day
    expect(plan.any((e) => e.dive.id == a), isFalse); // first dive: no previous

    // Only the ticked one (b) is written.
    return applySurfintFill(db, [plan.last]).then((n) {
      expect(n, 1);
      expect(db.getDive(b)!.surfaceInterval, '2:10');
      expect(db.getDive(d)!.surfaceInterval, isNull);
      expect(db.getDive(c)!.surfaceInterval, '43:15');
      expect([for (final e in planSurfintFill(db)) e.dive.id], [d]);
    });
  });

  test('overlapping dives are skipped', () {
    db.createDive(dateTime: DateTime(2024, 1, 1, 10), durationMin: 90);
    db.createDive(dateTime: DateTime(2024, 1, 1, 11), durationMin: 30);
    expect(planSurfintFill(db), isEmpty);
  });

  test('dives with a placeholder time (SSI without time) are approximate', () {
    db.createDive(dateTime: DateTime(2024, 1, 1, 9), durationMin: 50);
    db.createDive(dateTime: DateTime(2024, 1, 2, 12), durationMin: 50);
    db.createDive(dateTime: DateTime(2024, 1, 3, 12, 1), durationMin: 50);
    db.createDive(dateTime: DateTime(2024, 1, 4, 10, 30), durationMin: 50);
    db.createDive(dateTime: DateTime(2024, 1, 4, 14), durationMin: 50);
    final plan = planSurfintFill(db); // most recent first
    expect([for (final e in plan) e.approx], [false, true, true, true]);
  });
}
