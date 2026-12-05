// Surface interval on import. Dive computer: worked out from the logbook
// (batch order doesn't matter, a dive left out like a bounce doesn't count).
// Subsurface / UDDF files: their own value if they have one, else empty.
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/subsurface_import.dart';
import 'package:pandive/core/models/models.dart';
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

  bool dl(DateTime at, int min) => db.importDownloaded(DownloadedDive(
      fingerprint: at.toIso8601String(), datetime: at, divetimeSec: min * 60));

  group('dive computer', () {
    test('a batch coming newest first ends up relative to the logbook', () {
      final d0 = DateTime(2024, 1, 1, 10), d1 = DateTime(2024, 1, 2, 9);
      final d2 = DateTime(2024, 1, 2, 13), d3 = DateTime(2024, 1, 3, 9);
      dl(d0, 60);
      // Newest first; the 2-minute bounce at 12:40 on day 2 is unticked.
      dl(d3, 50);
      dl(d2, 45);
      dl(d1, 60);
      expect(si(d0), isNull); // first dive: nothing before
      expect(si(d1), '22:00'); // 11:00 -> 09:00
      expect(si(d2), '3:00'); // 10:00 -> 13:00 (bounce not counted)
      expect(si(d3), '19:15'); // 13:45 -> 09:00
    });

    test("an existing value that doesn't match the logbook is kept", () {
      final d0 = DateTime(2024, 1, 1, 10), d2 = DateTime(2024, 1, 1, 15);
      dl(d0, 60);
      dl(d2, 50);
      db.updateDive(db.listDives().first.id, {'Surfint': '0:05'});
      dl(DateTime(2024, 1, 1, 13), 30);
      expect(si(d2), '0:05');
    });
  });

  group('files', () {
    test('external import keeps the given value or leaves it empty', () {
      final d0 = DateTime(2024, 1, 1, 10), d1 = DateTime(2024, 1, 2, 9);
      final d2 = DateTime(2024, 1, 3, 9);
      db.importExternalDive(dateTime: d0, durationMin: 60);
      db.importExternalDive(
          dateTime: d1, durationMin: 60, surfaceInterval: '22:00');
      db.importExternalDive(dateTime: d2, durationMin: 60);
      expect(si(d1), '22:00');
      expect(si(d2), isNull); // not computed: Tools → Fill surface intervals
    });

    test('UDDF passedtime is read; infinity or missing stays empty', () async {
      String dive(String id, String at, String before) => '''
    <dive id="$id"><informationbeforedive><datetime>$at</datetime>$before
    </informationbeforedive><informationafterdive>
    <diveduration>3000</diveduration></informationafterdive></dive>''';
      final xml = '''<?xml version="1.0" encoding="utf-8"?>
<uddf xmlns="http://www.streit.cc/uddf/3.2/" version="3.2.0">
  <profiledata><repetitiongroup id="r1">
${dive('a', '2024-01-01T10:00:00', '<surfaceintervalbeforedive><infinity/></surfaceintervalbeforedive>')}
${dive('b', '2024-01-01T13:00:00', '<surfaceintervalbeforedive><passedtime>7800</passedtime></surfaceintervalbeforedive>')}
${dive('c', '2024-01-02T09:00:00', '')}
  </repetitiongroup></profiledata>
</uddf>''';
      expect(await importSubsurfaceXml(db, xml), 3);
      expect(si(DateTime(2024, 1, 1, 10)), isNull);
      expect(si(DateTime(2024, 1, 1, 13)), '2:10');
      expect(si(DateTime(2024, 1, 2, 9)), isNull);
    });

    test('Subsurface <surfacetime> is read; missing stays empty', () async {
      const xml = '''<divelog program='subsurface' version='3'><dives>
<dive date='2024-01-01' time='10:00:00' duration='50:00 min'></dive>
<dive date='2024-01-01' time='13:00:00' duration='50:00 min'>
  <surfacetime>130:00 min</surfacetime></dive>
<dive date='2024-01-02' time='09:00:00' duration='50:00 min'></dive>
</dives></divelog>''';
      expect(await importSubsurfaceXml(db, xml), 3);
      expect(si(DateTime(2024, 1, 1, 13)), '2:10');
      expect(si(DateTime(2024, 1, 2, 9)), isNull);
    });
  });
}
