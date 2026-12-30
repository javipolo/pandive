// The browser's database files, in a real browser (make test-web): what the
// published web app keeps the logbook in. sqlite3.wasm is a link to the app's,
// so a file that doesn't match the package fails here.
@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/db/open/sqlite_open.dart';

import '../support/new_dive.dart';

void main() {
  setUpAll(initSqlite);

  test('keeps the files in IndexedDB', () => expect(dbStorageKept, isTrue));

  test('a logbook is created, written and read back', () async {
    const path = '/created.ddb';
    final db = DivemateDb.createEmpty(path);
    newDive(db, DateTime(2024, 1, 1, 10), place: 'Medes');
    db.close();
    expect(dbFileExists(path), isTrue);
    final again = DivemateDb.open(path);
    expect(again.listDives().single.place, 'Medes');
    again.close();
  });

  test('replacing the logbook swaps its content; rubbish leaves it', () async {
    const path = '/mine.ddb';
    DivemateDb.createEmpty(path).close();
    final other = DivemateDb.createEmpty('/other.ddb');
    newDive(other, DateTime(2024, 1, 1, 10), place: 'Drive');
    other.close();
    await replaceLogbookFile(path, await readDbFile('/other.ddb'));
    await expectLater(replaceLogbookFile(path, [1, 2, 3]),
        throwsA(isA<InvalidLogbook>()));
    final db = DivemateDb.open(path);
    expect(db.listDives().single.place, 'Drive');
    db.close();
  });

  test('moving and deleting files', () async {
    await writeDbFile('/a', Uint8List.fromList([1, 2]));
    await writeDbFile('/b', Uint8List.fromList([3, 4, 5]));
    await moveDbFile('/a', '/b');
    expect(await readDbFile('/b'), [1, 2]); // nothing of the longer one left
    expect(dbFileExists('/a'), isFalse);
    await deleteDbFile('/b');
    expect(dbFileExists('/b'), isFalse);
    await expectLater(readDbFile('/b'), throwsStateError);
  });
}
