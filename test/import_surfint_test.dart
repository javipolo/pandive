// Surface interval filled on import, always relative to the logbook: order
// of the batch doesn't matter, and a dive left out (a bounce) doesn't count.
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:sqlite3/open.dart';

void main() {
  late Directory tmp;
  late DivemateDb db;

  setUp(() {
    open.overrideFor(
        OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
    tmp = Directory.systemTemp.createTempSync('pandive_imp_si');
    DivemateDb.createEmpty('${tmp.path}/a.ddb').close();
    db = DivemateDb.open('${tmp.path}/a.ddb');
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  String? si(DateTime at) =>
      db.listDives().firstWhere((d) => d.date == at).surfaceInterval;

  bool imp(DateTime at, double min, {bool surfint = true}) =>
      db.importExternalDive(dateTime: at, durationMin: min, surfint: surfint);

  test('a batch coming newest first ends up relative to the logbook', () {
    final d0 = DateTime(2024, 1, 1, 10), d1 = DateTime(2024, 1, 2, 9);
    final d2 = DateTime(2024, 1, 2, 13), d3 = DateTime(2024, 1, 3, 9);
    imp(d0, 60);
    // The computer gives the newest first; the 2-minute bounce at 12:40 on
    // day 2 is unticked and never imported.
    imp(d3, 50);
    imp(d2, 45);
    imp(d1, 60);
    expect(si(d0), isNull); // first dive: nothing before
    expect(si(d1), '22:00'); // 11:00 -> 09:00
    expect(si(d2), '3:00'); // 10:00 -> 13:00 (bounce not counted)
    expect(si(d3), '19:15'); // 13:45 -> 09:00
  });

  test("an existing value that doesn't match the logbook is kept", () {
    final d0 = DateTime(2024, 1, 1, 10), d2 = DateTime(2024, 1, 1, 15);
    imp(d0, 60);
    imp(d2, 50);
    final id2 = db.listDives().first.id;
    db.updateDive(id2, {'Surfint': '0:05'}); // e.g. from the computer
    imp(DateTime(2024, 1, 1, 13), 30);
    expect(si(d2), '0:05');
  });

  test('without surfint (SSI with no time) nothing is filled', () {
    final d0 = DateTime(2024, 1, 1, 10), d1 = DateTime(2024, 1, 2, 12);
    imp(d0, 60);
    imp(d1, 60, surfint: false);
    expect(si(d1), isNull);
  });
}
