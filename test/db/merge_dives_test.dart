// Merging dives: the profile keeps its real time scale and per-sample data,
// nothing known about the dives is lost, and it's all or nothing.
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
    tmp = Directory.systemTemp.createTempSync('pandive_merge');
    path = '${tmp.path}/a.ddb';
    DivemateDb.createEmpty(path).close();
    db = DivemateDb.open(path);
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  /// A downloaded dive at 10:[minute], one sample every [every] seconds.
  int download(int minute, int every, List<DiveSample Function(int ms)> samples,
      {double o2 = 0.21}) {
    final at = DateTime(2024, 5, 1, 10, minute);
    db.importDownloaded(DownloadedDive(
      fingerprint: 'f$minute',
      datetime: at,
      divetimeSec: every * (samples.length - 1),
      maxDepth: 10,
      gasmixes: [GasMix(o2, 0)],
      samples: [
        for (var i = 0; i < samples.length; i++) samples[i](i * every * 1000),
      ],
    ));
    return db.listDives().firstWhere((d) => d.date == at).id;
  }

  DiveSample Function(int) at(double depth,
          {int? ndl, int? tts, double ceiling = 0, int? gas, double? ppo2}) =>
      (ms) => DiveSample(ms, depth, 20,
          ndl: ndl, tts: tts, ceiling: ceiling, gasIndex: gas, ppo2: ppo2);

  test('parts sampled at different intervals keep their duration', () {
    final a = download(0, 10, [for (var i = 0; i < 7; i++) at(5)]); // 60 s
    final b = download(2, 2, [for (var i = 0; i < 31; i++) at(9)]); // 60 s
    final id = db.mergeDives([a, b], maxGapMin: 15);
    final p = db.diveProfile(id)!;
    expect(p.timesMinutes.last, closeTo(3, 0.2)); // 10:00 -> 10:03
    double at9(int i) => p.timesMinutes[i];
    final deep = [
      for (var i = 0; i < p.depths.length; i++)
        if (p.depths[i] == 9) at9(i),
    ];
    expect(deep.first, closeTo(2, 0.1));
    expect(deep.last, closeTo(3, 0.1));
  });

  test('deco, gas and sensor data per sample survive', () {
    final a = download(0, 10, [
      at(5, ndl: 50, gas: 0, ppo2: 0.3), at(5, ndl: 40, gas: 0, ppo2: 0.3),
    ]);
    final b = download(2, 10, [
      at(9, tts: 7, ceiling: 3, gas: 0, ppo2: 0.6),
      at(9, tts: 6, ceiling: 3, gas: 0, ppo2: 0.6),
    ], o2: 0.32);
    final id = db.mergeDives([a, b], maxGapMin: 15);
    final p = db.diveProfile(id)!;
    expect(p.ndl.first, 50);
    expect(p.ceiling.last, 3);
    expect(db.getDive(id)!.deco, isTrue);
    expect(p.tts.last, 6);
    expect(p.ppo2.first, 0.3);
    expect(p.ppo2.last, 0.6);
    final gas = db.gasPerSample(id)!;
    expect(gas, hasLength(p.depths.length));
    expect(gas.first, 0);
    expect(gas.last, 1); // the second dive's cylinder goes after the first's
    expect(db.diveTanks(id)[1].o2, closeTo(32, 0.01));
  });

  test('dives without a profile keep average depth and temperature', () {
    final a = newDive(db, DateTime(2024, 5, 1, 10),
        durationMin: 30, avgDepth: 10, maxDepth: 20, waterTemp: 18);
    final b = newDive(db, DateTime(2024, 5, 1, 10, 35),
        durationMin: 10, avgDepth: 6, maxDepth: 8, waterTemp: 16);
    final d = db.getDive(db.mergeDives([a, b], maxGapMin: 15))!;
    expect(d.avgDepth, closeTo(9, 0.01)); // weighted by time
    expect(d.waterTemp, 16);
    expect(d.maxDepth, 20);
  });

  test('buddies written as text are kept next to the linked ones', () {
    final bob = db.findOrCreateBuddy('Bob');
    final a = newDive(db, DateTime(2024, 5, 1, 10), durationMin: 30, buddy: 'Anna');
    final b = newDive(db, DateTime(2024, 5, 1, 10, 35),
        durationMin: 10, buddy: 'Bob', buddyIds: '$bob');
    final id = db.mergeDives([a, b], maxGapMin: 15);
    expect(db.getDive(id)!.buddy, allOf(contains('Anna'), contains('Bob')));
    expect(db.diveBuddies(id).map((b) => b.name), ['Bob']);
  });

  test('a first dive without a profile counts in the average', () {
    final a = newDive(db, DateTime(2024, 5, 1, 9, 30), durationMin: 25, avgDepth: 20);
    final b = download(0, 60, [
      for (var i = 0; i < 26; i++) (ms) => DiveSample(ms, 10, 20),
    ]);
    final durationB = db.getDive(b)!.durationMin!;
    final avgB = db.getDive(b)!.avgDepth!;
    db.mergeDives([a, b], maxGapMin: 15);
    expect(db.getDive(a)!.avgDepth,
        closeTo((25 * 20 + durationB * avgB) / (25 + durationB), 0.01));
  });

  test('fails with nothing to merge, instead of returning a fake id', () {
    expect(() => db.mergeDives([999], maxGapMin: 15), throwsArgumentError);
  });

  test('if it fails halfway nothing changes', () {
    final a = newDive(db, DateTime(2024, 5, 1, 10), durationMin: 30, maxDepth: 5);
    final b = newDive(db, DateTime(2024, 5, 1, 10, 35), durationMin: 10, maxDepth: 9);
    sqlite3.open(path)
      ..execute('CREATE TRIGGER boom BEFORE UPDATE OF Status ON Logbook '
          "BEGIN SELECT RAISE(ABORT, 'boom'); END")
      ..close();
    expect(() => db.mergeDives([a, b], maxGapMin: 15),
        throwsA(isA<SqliteException>()));
    expect(db.getDive(a)!.maxDepth, 5);
    expect(db.getDive(a)!.durationMin, 30);
    expect(db.listDives().length, 2);
  });
}
