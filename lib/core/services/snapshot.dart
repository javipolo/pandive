/// Consistent copy of an open logbook, with its last-write stamp.
library;

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/db/open/sqlite_open.dart';

/// Content of [db] and the stamp it had at that same instant. Safe while the
/// app keeps writing, unlike copying the file.
Future<(List<int>, String?)> snapshotBytes(DivemateDb db) async {
  final path =
      tempDbPath('pandive-snap-${DateTime.now().microsecondsSinceEpoch}.ddb');
  final stamp = db.lastWriteRaw;
  try {
    db.snapshotTo(path);
    return (await readDbFile(path), stamp);
  } finally {
    await deleteDbFile(path);
  }
}
