// Surface interval: parse DiveMate's "H:MM", readable format, and the
// computed value matching the stored one on the real .ddb (if present).
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/dives/logic/surface_interval.dart';
import 'package:sqlite3/open.dart';

void main() {
  test('parseSurfint reads H:MM with hours over 24', () {
    expect(parseSurfint('0:02'), 2);
    expect(parseSurfint('3:36'), 216);
    expect(parseSurfint('167:02'), 167 * 60 + 2);
    expect(parseSurfint(''), isNull);
    expect(parseSurfint(null), isNull);
    expect(parseSurfint('abc'), isNull);
  });

  test('formatInterval', () {
    expect(formatInterval(42), '42 min');
    expect(formatInterval(216), '3 h 36 min');
    expect(formatInterval(65), '1 h 05 min');
    expect(formatInterval(167 * 60 + 2), '6 d 23 h');
  });

  final dbFile = File('DiveMate.ddb');
  if (!dbFile.existsSync()) return;
  open.overrideFor(
      OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));

  test('computed interval matches stored Surfint on the real db', () {
    final db = DivemateDb.open('DiveMate.ddb', readOnly: true);
    addTearDown(db.close);
    var checked = 0;
    for (final d in db.listDives().take(60)) {
      final stored = parseSurfint(d.surfaceInterval);
      if (stored == null || stored < 60) continue;
      final prev = db.previousDive(d.id);
      if (prev?.date == null || d.date == null) continue;
      final end = prev!.date!
          .add(Duration(seconds: ((prev.durationMin ?? 0) * 60).round()));
      final computed = d.date!.difference(end).inMinutes;
      // Computer clock vs. logged start/duration rounding: allow 1 h slack.
      expect((computed - stored).abs(), lessThan(70), reason: '${d.date}');
      checked++;
    }
    expect(checked, greaterThan(10));
  });
}
