// Saving the dives picked after a computer download (download_items.dart):
// chunked transactions, progress, pending cache and fingerprint.
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dive_computer/widgets/download_items.dart';
import 'package:sqlite3/open.dart';

void main() {
  late Directory tmp;
  late DivemateDb db;

  setUp(() {
    open.overrideFor(
        OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
    tmp = Directory.systemTemp.createTempSync('pandive_dlsave');
    final path = '${tmp.path}/a.ddb';
    DivemateDb.createEmpty(path).close();
    db = DivemateDb.open(path);
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  DownloadedDive dive(int i) => DownloadedDive(
        fingerprint: 'fp$i',
        datetime: DateTime(2030, 1, 1).add(Duration(hours: i * 3)),
        divetimeSec: 1800,
        maxDepth: 12,
        gasmixes: const [GasMix(0.32, 0)],
        samples: const [
          DiveSample(0, 0, 20, gasIndex: 0, ppo2: 0.3, cns: 1),
          DiveSample(60, 12, 19, gasIndex: 0, ppo2: 0.7, cns: 2),
        ],
      );

  test('saves the ticked ones in chunks, reporting progress', () async {
    final dives = [for (var i = 0; i < 45; i++) dive(i)];
    for (final d in dives.take(3)) {
      db.addPending('dev', d);
    }
    final items = [for (final d in dives) (dive: d, pending: false)];
    final selected = {for (final d in dives.skip(5)) d.fingerprint};
    final progress = <(int, int)>[];

    final added = await applyDownloadSelection(
      db: db, deviceId: 'dev', items: items, selected: selected,
      deviceDives: dives, onProgress: (d, t) => progress.add((d, t)),
    );

    expect(added, 40);
    expect(db.countDives(), 40);
    expect(progress.last, (45, 45));
    expect(progress.length, greaterThan(1)); // more than one chunk
    expect(db.listPending('dev'), isEmpty); // saved or discarded
    expect(db.fingerprintFor('dev'), 'fp0');
  });

  test('a second download from the same device saves (no PandiveMeta clash)',
      () async {
    Future<int> save(List<DownloadedDive> ds) => applyDownloadSelection(
          db: db, deviceId: 'dev',
          items: [for (final d in ds) (dive: d, pending: false)],
          selected: {for (final d in ds) d.fingerprint}, deviceDives: ds,
        );
    expect(await save([dive(1)]), 1);
    expect(await save([dive(2)]), 1); // fingerprint row already exists
    expect(db.fingerprintFor('dev'), 'fp2');
  });
}
