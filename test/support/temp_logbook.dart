import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';

/// A new empty logbook in a temp folder; closed and deleted after the test.
DivemateDb tempLogbook() {
  final dir = Directory.systemTemp.createTempSync('pandive_test');
  final db = DivemateDb.createEmpty('${dir.path}/logbook.ddb');
  addTearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });
  return db;
}
