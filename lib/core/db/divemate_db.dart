/// Access layer for the DiveMate database (.ddb, SQLite).
///
/// Pandive uses the same format as DiveMate (no migration). Opens the file and
/// exposes queries/writes over the subset of columns the app uses.
/// The implementation is split into `part`s: reads, profile, stats and writes.
library;

import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';

import 'package:sqlite3/common.dart';

import 'package:pandive/core/db/open/sqlite_open.dart';

import 'package:pandive/core/geo/coords.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/gas_consumption.dart';
import 'package:pandive/core/surface_interval.dart';
import 'package:pandive/core/text/collate.dart';

part 'dives/db_queries.dart';
part 'dives/db_profile.dart';
part 'dives/db_stats.dart';
part 'dives/db_writes.dart';
part 'dives/db_dive_draft.dart';
part 'transfer/db_import.dart';
part 'schema/db_create.dart';
part 'schema/db_schema.dart';
part 'transfer/db_copy.dart';
part 'schema/db_helpers.dart';
part 'lists/db_buddies.dart';
part 'lists/db_buddies_merge.dart';
part 'lists/db_trips.dart';
part 'lists/db_ports.dart';
part 'lists/db_sites.dart';
part 'lists/db_coords.dart';
part 'dives/db_tanks.dart';
part 'lists/db_tags.dart';
part 'dives/db_bulk.dart';
part 'dives/db_merge.dart';
part 'transfer/db_pending.dart';
part 'lists/db_dive_types.dart';
part 'transfer/db_computers.dart';
part 'schema/db_encode.dart';
part 'transfer/db_fingerprints.dart';
part 'transfer/db_import_ext.dart';
part 'lists/db_documents.dart';
part 'schema/db_meta.dart';
part 'dives/db_numbering.dart';
part 'dives/db_surfint.dart';

class DivemateDb {
  final CommonDatabase _db;
  int? _ownerId;

  DivemateDb._(this._db);

  /// Opens an existing .ddb at [path]. For writing it must be a logbook: throws
  /// [InvalidLogbook], without touching the file, if it isn't.
  factory DivemateDb.open(String path, {bool readOnly = false}) {
    final db = openSqlite(path, readOnly: readOnly);
    if (!readOnly) {
      if (!_isLogbook(db)) {
        db.close();
        throw const InvalidLogbook();
      }
      _ensurePandiveSchema(db);
      _ensureLastWriteTriggers(db); // UTC last-write stamp
    }
    final inst = DivemateDb._(db);
    if (!readOnly) inst.fillMissingFigures();
    return inst;
  }

  /// Creates a new empty DiveMate database at [path] (with one diver).
  factory DivemateDb.createEmpty(String path) {
    final db = openSqlite(path, create: true);
    _createSchema(db);
    _ensurePandiveSchema(db);
    _ensureLastWriteTriggers(db);
    return DivemateDb._(db);
  }

  void close() => _db.close();

  /// Runs [f] in a transaction (all or nothing). Grouping many writes
  /// like this is much faster: without it each statement does its own commit
  /// to disk. Inside another transaction it just runs as part of it, so the
  /// methods that need one can call it themselves.
  T inTransaction<T>(T Function() f) {
    if (!_db.autocommit) return f();
    _db.execute('BEGIN');
    try {
      final r = f();
      _db.execute('COMMIT');
      return r;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// "Owner" DiverID = the profile with the most dives (see owner_id in the CLI).
  /// A .ddb may contain several diver profiles (demo/imports).
  int? get ownerId {
    if (_ownerId != null) return _ownerId;
    final rows = _db.select(
      'SELECT DiverID FROM Logbook GROUP BY DiverID '
      'ORDER BY COUNT(*) DESC LIMIT 1',
    );
    if (rows.isEmpty) return null;
    return _ownerId = rows.first['DiverID'] as int?;
  }

  /// Checks that the file looks like a valid DiveMate DB.
  bool get looksValid => _isLogbook(_db);
}

/// The file isn't a DiveMate/PanDive logbook.
class InvalidLogbook implements Exception {
  const InvalidLogbook();
  @override
  String toString() => 'Not a DiveMate/PanDive logbook';
}

bool _isLogbook(CommonDatabase db) {
  try {
    return db
        .select("SELECT 1 FROM sqlite_master WHERE type='table' AND name='Logbook'")
        .isNotEmpty;
  } on SqliteException catch (e) {
    // Not even a SQLite file. Anything else (locked, I/O) is another problem.
    if (e.resultCode == SqlError.SQLITE_NOTADB) return false;
    rethrow;
  }
}

/// Throws [InvalidLogbook] unless the file at [path] is a logbook. Doesn't
/// modify it.
void checkLogbookFile(String path) {
  final db = openSqlite(path, readOnly: true);
  try {
    if (!_isLogbook(db)) throw const InvalidLogbook();
  } finally {
    db.close();
  }
}

/// Replaces the (closed) logbook file at [path] with [bytes], once checked that
/// they are a logbook. If anything fails, the file at [path] is left as it was.
Future<void> replaceLogbookFile(String path, List<int> bytes) async {
  final incoming = '$path.new'; // same folder: the final step is a rename
  try {
    await writeDbFile(incoming, bytes);
    checkLogbookFile(incoming);
    await moveDbFile(incoming, path);
  } finally {
    await deleteDbFile(incoming);
  }
}
