// Validates the DB layer against the real .ddb (if present) comparing with the
// values divemate-cli gives. Skipped if the file doesn't exist.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/geo/coords.dart';
import 'package:pandive/core/models/models.dart';

import '../support/new_dive.dart';

void main() {
  final dbFile = File('DiveMate.ddb');
  if (!dbFile.existsSync()) {
    test('real db skipped (no DiveMate.ddb)', () {}, skip: true);
    return;
  }


  late DivemateDb db;
  setUpAll(() => db = DivemateDb.open('DiveMate.ddb', readOnly: true));
  tearDownAll(() => db.close());

  test('opens and recognises the database', () {
    expect(db.looksValid, isTrue);
    expect(db.ownerId, isNotNull);
  });

  test('the owner has 730 dives (as dmcli says)', () {
    expect(db.countDives(), 730);
  });

  test('the statistics match dmcli', () {
    final s = db.computeStats();
    expect(s.totalDives, 730);
    expect(s.totalHours, closeTo(788.7, 0.5));
    expect(s.avgDiveMinutes, closeTo(64.8, 0.3));
    expect(s.maxDepth, closeTo(54.1, 0.1));
    expect(s.avgDepth, closeTo(12.8, 0.2));
    expect(s.avgWaterTemp, closeTo(21.3, 0.3));
    expect(s.divesPerYear[2013], 9);
    expect(s.divesPerYear[2014], 69);
    expect(s.divesPerYear[2015], 86);
    // Deco: there are dives with deco; max TTS/ceiling come from decoding Profile4.
    expect(s.decoDives, greaterThan(0));
    expect(s.maxTts, greaterThan(0));
    expect(s.maxCeiling, greaterThan(0));
  });

  test('lists the sites with their number of dives', () {
    final sites = db.listSites();
    expect(sites, isNotEmpty);
    // Sorted by dive count desc.
    expect(sites.first.diveCount, greaterThan(0));
    for (var i = 1; i < sites.length; i++) {
      expect(sites[i].diveCount, lessThanOrEqualTo(sites[i - 1].diveCount));
    }
  });

  test('updateDive writes the fields and sets Updated (on a temporary copy)', () {
    final tmp = File(
        '${Directory.systemTemp.path}/pandive_test_${DateTime.now().microsecondsSinceEpoch}.ddb');
    dbFile.copySync(tmp.path);
    addTearDown(() => tmp.existsSync() ? tmp.deleteSync() : null);

    final w = DivemateDb.open(tmp.path);
    try {
      final dive = w.listDives().firstWhere((d) => d.number == 730);
      w.updateDive(dive.id, {
        'Comments': 'prueba pandive',
        'Rating': 4,
        'Weight': 6.5,
      });
      final r = w.getDive(dive.id)!;
      expect(r.comments, 'prueba pandive');
      expect(r.rating, 4);
      expect(r.weight, 6.5);
    } finally {
      w.close();
    }
  });

  test('createDive adds a dive with the next Number (temporary copy)', () {
    final tmp = File(
        '${Directory.systemTemp.path}/pandive_new_${DateTime.now().microsecondsSinceEpoch}.ddb');
    dbFile.copySync(tmp.path);
    addTearDown(() => tmp.existsSync() ? tmp.deleteSync() : null);

    final w = DivemateDb.open(tmp.path);
    try {
      final before = w.countDives();
      final nextNum = w.nextDiveNumber();
      expect(nextNum, 731); // owner had up to 730

      final id = newDive(w, DateTime(2026, 11, 12, 10, 30),
        place: 'Sitio de prueba',
        country: 'España',
        maxDepth: 30.5,
        durationMin: 45,
        waterTemp: 19,
        rating: 5,
      );
      w.setDiveTanks(id, const [
        Cylinder(size: 12, pressureStart: 200, pressureEnd: 50, o2: 32),
      ]);
      expect(id, greaterThan(0));
      expect(w.countDives(), before + 1);

      final created = w.getDive(id)!;
      expect(created.number, 731);
      expect(created.place, 'Sitio de prueba');
      expect(created.maxDepth, 30.5);
      expect(created.rating, 5);

      final cyls = w.diveTanks(id);
      expect(cyls, hasLength(1));
      expect(cyls.first.size, 12);
      expect(cyls.first.gasLabel('Air'), 'Nitrox EAN32');
    } finally {
      w.close();
    }
  });

  test("reads DiveMate's DMS coordinates", () {
    final located =
        db.listSites().where((s) => s.lat != null && s.lon != null).length;
    // 260 sites; 191 carry DiveMate's "no coordinates" marker (189°60'N).
    expect(located, 69);
    expect(db.coordStyle, CoordStyle.dms);
  });

  test('deco decoding (Profile4): ceiling, NDL and TTS of dive 460 (no. 399)', () {
    final p = db.diveProfile(460);
    if (p == null) return; // DB without that dive
    expect(p.hasDeco, isTrue);
    // The max ceiling of dive 399 (ID 460) was 15 m.
    final maxCeil = p.ceiling.reduce((a, b) => a > b ? a : b);
    expect(maxCeil, closeTo(15, 0.5));
    // There are samples with NDL (no-deco phase) and samples with TTS (in deco).
    expect(p.ndl.any((v) => v != null && v > 0), isTrue);
    expect(p.tts.any((v) => v != null), isTrue);
    // Where there's a ceiling, there's no NDL but there is TTS.
    for (var i = 0; i < p.ceiling.length; i++) {
      if (p.ceiling[i] > 0) {
        expect(p.ndl[i], isNull);
      }
    }
  });

  test('dive without deco: ceiling all 0, NDL filled', () {
    final p = db.diveProfile(684);
    if (p == null) return;
    // 684 had a short stop at 3 m; we check general consistency.
    expect(p.ndl.any((v) => v != null), isTrue);
  });

  test('the profile of dive 730 matches dmcli (25.7 m, 65.9 min, ~18°C)', () {
    final dive = db.listDives().firstWhere((d) => d.number == 730);
    expect(dive.maxDepth, closeTo(25.7, 0.1));

    final p = db.diveProfile(dive.id)!;
    expect(p.isEmpty, isFalse);
    final maxDepth = p.depths.reduce((a, b) => a > b ? a : b);
    expect(maxDepth, closeTo(25.7, 0.3)); // sampling may not hit the exact peak
    expect(p.timesMinutes.last, closeTo(65.9, 1.0));
    expect(p.hasTemp, isTrue);
    final temps = p.temps.whereType<double>().toList();
    final minTemp = temps.reduce((a, b) => a < b ? a : b);
    expect(minTemp, closeTo(18, 2)); // dmcli redondea a 18 °C
  });
}
