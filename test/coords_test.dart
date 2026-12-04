// Coordinates: DiveMate's DMS text and decimal degrees are both read; writes
// follow the logbook's style; the tool converts every site.
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/geo/coords.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  group('parseCoord', () {
    test('DiveMate DMS', () {
      expect(parseCoord('41°43\'18.84"N'), closeTo(41.721900, 1e-6));
      expect(parseCoord('2°56\'21.09"W'), closeTo(-2.939192, 1e-6));
      expect(parseCoord('19°23\'50.18"S'), closeTo(-19.397272, 1e-6));
      expect(parseCoord('42°03\'6.38"N'), closeTo(42.051772, 1e-6));
    });
    test('decimal, comma, sign, number', () {
      expect(parseCoord('41.721900'), 41.7219);
      expect(parseCoord('-2.5'), -2.5);
      expect(parseCoord('41,5'), 41.5);
      expect(parseCoord(3.25), 3.25);
    });
    test('degrees + minutes, hemisphere first', () {
      expect(parseCoord("41°43.314'N"), closeTo(41.7219, 1e-6));
      expect(parseCoord('S 8° 30\' 0"'), -8.5);
    });
    test('empty or garbage', () {
      expect(parseCoord(null), isNull);
      expect(parseCoord(''), isNull);
      expect(parseCoord('abc'), isNull);
      expect(parseCoord('41°75\'0"N'), isNull);
    });
  });

  group('formatCoord', () {
    test('DMS like DiveMate writes it', () {
      expect(formatCoord(41.7219, isLat: true, style: CoordStyle.dms),
          '41°43\'18.84"N');
      expect(formatCoord(-2.939192, isLat: false, style: CoordStyle.dms),
          '2°56\'21.09"W');
      expect(formatCoord(42.051772, isLat: true, style: CoordStyle.dms),
          '42°03\'6.38"N');
    });
    test('rounding carries into the minute', () {
      expect(formatCoord(1 + 59.9999 / 3600, isLat: true, style: CoordStyle.dms),
          '1°01\'0.00"N');
    });
    test('decimal and out of range', () {
      expect(formatCoord(-2.5, isLat: false, style: CoordStyle.decimal),
          '-2.500000');
      expect(formatCoord(95, isLat: true, style: CoordStyle.dms), isNull);
    });
    test('round trip through DMS keeps 2-decimal seconds', () {
      for (final v in [41.7219, -0.000123, 179.99, -89.5]) {
        final s = formatCoord(v, isLat: v.abs() <= 90, style: CoordStyle.dms);
        expect(parseCoord(s), closeTo(v, 1 / 360000));
      }
    });
  });

  group('logbook', () {
    late Directory tmp;
    late String path;
    late DivemateDb db;
    setUp(() {
      open.overrideFor(
          OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
      tmp = Directory.systemTemp.createTempSync('pandive_coords');
      path = '${tmp.path}/a.ddb';
      DivemateDb.createEmpty(path).close();
      db = DivemateDb.open(path);
    });
    tearDown(() {
      db.close();
      tmp.deleteSync(recursive: true);
    });

    // Raw SQL through a second connection, to see/plant the stored text.
    T raw<T>(T Function(Database c) f) {
      final c = sqlite3.open(path);
      try {
        return f(c);
      } finally {
        c.dispose();
      }
    }

    String? rawLat(int id) => raw((c) =>
        c.select('SELECT Lat FROM Place WHERE ID=?', [id]).first['Lat']
            as String?);

    test('empty logbook writes decimal', () {
      final id = db.createSite({'Place': 'A', 'Lat': 41.5, 'Lon': 2.5});
      expect(rawLat(id), '41.500000');
      expect(db.coordStyle, CoordStyle.decimal);
    });

    test('a DiveMate logbook is read and keeps writing DMS', () {
      raw((c) => c.execute('INSERT INTO Place (Place, Lat, Lon) VALUES (?,?,?)',
          ['Medes', '42°03\'6.38"N', '3°13\'18.30"E']));
      final medes = db.listSites().single;
      expect(medes.lat, closeTo(42.0518, 1e-4));
      expect(medes.lon, closeTo(3.2217, 1e-4));
      expect(db.coordStyle, CoordStyle.dms);

      // New site from the editor (decimal text) and an edit: stored as DMS.
      final id = db.createSite({'Place': 'B', 'Lat': '41.7219', 'Lon': '-2.5'});
      expect(rawLat(id), '41°43\'18.84"N');
      db.updateSite(id, {'Lat': '-8.5'});
      expect(rawLat(id), '8°30\'0.00"S');
      // findOrCreateSite doesn't mistake DMS for "no coordinates".
      db.findOrCreateSite('Medes', lat: 1, lon: 1);
      expect(rawLat(medes.id), '42°03\'6.38"N');
    });

    test('DiveMate no-coordinates marker', () {
      expect(parseLat('189°60\'0.00"N'), isNull);
      expect(parseLat('189°59\'60.00"N'), isNull);
      expect(parseLon('170°00\'0.00"W'), -170);
      expect(coordStyleOf('189°60\'0.00"N'), isNull);
      final id = db.createSite({'Place': 'Real', 'Lat': 41.5, 'Lon': 2.5});
      db.convertCoordinates(CoordStyle.dms);
      raw((c) => c.execute('INSERT INTO Place (Place, Lat, Lon) VALUES (?,?,?)',
          ['Unknown', '189°60\'0.00"N', '170°00\'0.00"W']));
      expect(db.listSites().firstWhere((s) => s.name == 'Unknown').lat, isNull);
      // To DMS leaves it; to decimal empties it (and converts the real one).
      expect(db.convertCoordinates(CoordStyle.dms), 0);
      expect(db.convertCoordinates(CoordStyle.decimal), 2);
      expect(rawLat(id), '41.500000');
      expect(db.coordStyleCounts()[CoordStyle.dms], 0);
    });

    test('convertCoordinates both ways', () {
      db.createSite({'Place': 'A', 'Lat': 41.7219, 'Lon': -2.939192});
      db.createSite({'Place': 'B', 'Lat': 10.0, 'Lon': 20.0});
      db.createSite({'Place': 'No coords'});
      expect(db.convertCoordinates(CoordStyle.dms), 2);
      expect(db.coordStyleCounts(),
          {CoordStyle.dms: 2, CoordStyle.decimal: 0});
      expect(db.convertCoordinates(CoordStyle.dms), 0);
      expect(db.convertCoordinates(CoordStyle.decimal), 2);
      final a = db.listSites().firstWhere((s) => s.name == 'A');
      expect(a.lat, closeTo(41.7219, 1e-6));
      expect(a.lon, closeTo(-2.939192, 1e-6));
    });
  });
}
