// The profile columns as DiveMate writes them, read from hand-made rows (the
// real logbook of real_db_test.dart isn't in the repo).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/new_dive.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('pandive_format'));
  tearDown(() => tmp.deleteSync(recursive: true));

  DiveProfile? read(Map<String, Object?> columns) {
    final path = '${tmp.path}/a.ddb';
    if (File(path).existsSync()) File(path).deleteSync();
    final made = DivemateDb.createEmpty(path);
    final id = newDive(made, DateTime(2024, 1, 1, 10));
    made.close();
    sqlite3.open(path)
      ..execute(
          'UPDATE Logbook SET ${columns.keys.map((c) => '$c = ?').join(', ')} '
          'WHERE ID = ?',
          [...columns.values, id])
      ..close();
    final db = DivemateDb.open(path);
    addTearDown(db.close);
    return db.diveProfile(id);
  }

  // Depth: 4 digits of decimetres in 12 characters.
  const depths = '000000000000' '010500000000' '030200000000';

  test('depth, temperature and deco of every sample', () {
    final p = read({
      'ProfileInt': 20,
      'Profile': depths,
      // Centi-°C in 11 characters, 0 = no reading.
      'Profile2': '00000000000' '18250000000' '17000000000',
      // NDL NDL 000, or in deco TTS, minutes of the stop and its depth.
      'Profile4': '099099000' '060060000' '012003006',
    })!;
    expect(p.timesMinutes, [0, 20 / 60, 40 / 60]);
    expect(p.depths, [0, 10.5, 30.2]);
    expect(p.temps, [null, 18.25, 17]);
    expect(p.ceiling, [0, 0, 6]);
    expect(p.ndl, [99, 60, null]);
    expect(p.tts, [null, null, 12]);
  });

  test('columns that do not match the depths are left out', () {
    final p = read({
      'ProfileInt': 20,
      'Profile': depths,
      'Profile2': '18250000000',
      'Profile4': '099099000',
    })!;
    expect(p.hasTemp, isFalse);
    expect(p.hasDeco, isFalse);
    expect(p.ndl, [null, null, null]);
  });

  test('a cut profile, or one without interval, is no profile', () {
    expect(read({'ProfileInt': 20, 'Profile': depths.substring(3)}), isNull);
    expect(read({'ProfileInt': 0, 'Profile': depths}), isNull);
  });
}
