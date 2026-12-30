// What a dive downloaded from the computer leaves in the logbook.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import '../support/temp_logbook.dart';

void main() {
  test('importDownloaded stores the profile and skips duplicates', () {
    final w = tempLogbook();
    final dl = DownloadedDive(
      fingerprint: 'deadbeef',
      datetime: DateTime(2031, 3, 4, 9, 30),
      divetimeSec: 1800,
      maxDepth: 10,
      avgDepth: 7,
      tempMin: 19,
      gasmixes: const [GasMix(0.32, 0)],
      samples: const [
        DiveSample(0, 5, 20),
        DiveSample(10000, 10, 19),
        DiveSample(20000, 8, null),
      ],
    );
    final before = w.countDives();
    expect(w.importDownloaded(dl, computer: 'Shearwater Peregrine'), isTrue);
    expect(w.countDives(), before + 1);
    // re-import: dedupe by date/time
    expect(w.importDownloaded(dl, computer: 'Shearwater Peregrine'), isFalse);
    expect(w.countDives(), before + 1);

    final dive = w.listDives().firstWhere((d) => d.date == DateTime(2031, 3, 4, 9, 30));
    expect(dive.maxDepth, 10);
    expect(dive.computer, 'Shearwater Peregrine');
    final p = w.diveProfile(dive.id)!;
    expect(p.intervalSeconds, 10);
    expect(p.depths, [5.0, 10.0, 8.0]);
    expect(p.temps[0], 20);
    expect(p.temps[1], 19);
    expect(p.temps[2], isNull);
  });

  test('deco data read back from Profile4 is what the computer sent', () {
    final w = tempLogbook();
    w.importDownloaded(DownloadedDive(
      fingerprint: 'deco',
      datetime: DateTime(2025, 1, 1, 10),
      samples: const [
        DiveSample(0, 0, 18, ndl: 99),
        DiveSample(10000, 40, 18, ndl: 0),
        DiveSample(20000, 40, 18, ceiling: 6, tts: 14),
        DiveSample(30000, 6, 18, ceiling: 3, tts: 1200), // over 3 digits
        DiveSample(40000, 0, 18, ndl: 12),
      ],
    ));
    final p = w.diveProfile(w.listDives().single.id)!;
    expect(p.ceiling, [0, 0, 6, 3, 0]);
    expect(p.tts, [null, null, 14, 999, null]);
    expect(p.ndl, [99, 0, null, null, 12]);
  });

  test('stats and records find the deco dive', () {
    final w = tempLogbook();
    for (final (day, tts) in const [(1, 5), (2, 20)]) {
      w.importDownloaded(DownloadedDive(
        fingerprint: '$day',
        datetime: DateTime(2025, 1, day, 10),
        samples: [
          for (var i = 0; i < 5; i++)
            DiveSample(i * 60000, 30, 18, ceiling: i < 3 ? 6 : 0, tts: tts),
        ],
      ));
    }
    expect(w.computeStats().decoDives, 2);
    expect(w.computeStats().maxTts, 20);
    expect(w.computeStats().maxCeiling, 6);
    final r = w.personalRecords();
    expect(r.highestTts!.value, 20);
    expect(r.highestTts!.date, DateTime(2025, 1, 2, 10));
    expect(r.longestCeiling!.value, 3);
  });

  test('dives downloaded before Deco was stored count too', () {
    final dir = Directory.systemTemp.createTempSync('pandive_deco');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/a.ddb';
    DivemateDb.createEmpty(path)
      ..importDownloaded(DownloadedDive(
        fingerprint: 'x',
        datetime: DateTime(2025, 1, 1, 10),
        samples: const [
          DiveSample(0, 30, 18, ceiling: 3, tts: 5),
          DiveSample(60000, 0, 18, ndl: 9),
        ],
      ))
      ..close();
    sqlite3.open(path)
      ..execute('UPDATE Logbook SET Deco = NULL')
      ..close();
    final db = DivemateDb.open(path);
    addTearDown(db.close);
    expect(db.computeStats().decoDives, 1);
  });

  test('pending: add → list → remove ("once more" cycle)', () {
    final w = tempLogbook();
    const dev = 'AA:BB';
    const dl = DownloadedDive(
      fingerprint: 'cafe',
      divetimeSec: 600,
      maxDepth: 12,
      samples: [DiveSample(0, 3, 20), DiveSample(10000, 12, 19)],
    );
    expect(w.listPending(dev), isEmpty);
    w.addPending(dev, dl);
    final back = w.listPending(dev);
    expect(back, hasLength(1));
    expect(back.first.fingerprint, 'cafe');
    expect(back.first.samples, hasLength(2));
    expect(back.first.maxDepth, 12);
    w.removePending(dev, 'cafe');
    expect(w.listPending(dev), isEmpty);
  });

  test('importDownloaded computes and stores DepthAvg if the device does not give it', () {
    final w = tempLogbook();
    w.importDownloaded(const DownloadedDive(
      fingerprint: 'z',
      datetime: null,
      maxDepth: 10,
      samples: [DiveSample(0, 6, 20), DiveSample(10000, 10, 20)],
    ));
    final d = w.listDives().single;
    expect(d.avgDepth, closeTo(8, 0.01)); // average of 6 and 10
  });

  test('importDownloaded stores the lowest (Watertemp) and mean (PandiveAvgTemp) temperature', () {
    final w = tempLogbook();
    w.importDownloaded(const DownloadedDive(
      fingerprint: 'tt',
      datetime: null,
      samples: [
        DiveSample(0, 5, 22),
        DiveSample(10000, 10, 18),
        DiveSample(20000, 8, 20),
      ],
    ));
    final d = w.listDives().single;
    expect(d.waterTemp, closeTo(18, 0.01)); // minimum
    expect(w.diveAvgTemp(d.id), closeTo(20, 0.01)); // media (22+18+20)/3
  });

  test('dive computers: add / list / saved / remove', () {
    final w = tempLogbook();
    expect(w.listComputers(), isEmpty);
    w.addComputer('AA:BB', 'Peregrine',
        vendor: 'Shearwater', product: 'Peregrine');
    expect(w.isComputerSaved('AA:BB'), isTrue);
    expect(w.isComputerSaved('CC:DD'), isFalse);
    final c = w.listComputers().single;
    expect(c.name, 'Peregrine');
    expect(c.vendor, 'Shearwater');
    w.removeComputer('AA:BB');
    expect(w.listComputers(), isEmpty);
  });
}
