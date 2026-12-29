/// Access layer for the DiveMate database (.ddb, SQLite).
///
/// Pandive uses the same format as DiveMate (no migration). Opens the file and
/// exposes queries/writes over the subset of columns the app uses.
/// The implementation is split into `part`s: reads, profile, stats and writes.
library;

import 'dart:convert';
import 'dart:math';

import 'package:sqlite3/common.dart';

import 'open/sqlite_open.dart';

import '../geo/coords.dart';
import '../models/models.dart';
import '../sac.dart';
import '../surface_interval.dart';
import '../text/collate.dart';

part 'db_queries.dart';
part 'db_profile.dart';
part 'db_stats.dart';
part 'db_writes.dart';
part 'db_dive_draft.dart';
part 'db_import.dart';
part 'db_create.dart';
part 'db_helpers.dart';
part 'db_buddies.dart';
part 'db_buddies_merge.dart';
part 'db_trips.dart';
part 'db_ports.dart';
part 'db_sites.dart';
part 'db_coords.dart';
part 'db_tanks.dart';
part 'db_tags.dart';
part 'db_bulk.dart';
part 'db_merge.dart';
part 'db_pending.dart';
part 'db_dive_types.dart';
part 'db_computers.dart';
part 'db_encode.dart';
part 'db_sync.dart';
part 'db_import_ext.dart';
part 'db_documents.dart';
part 'db_meta.dart';
part 'db_numbering.dart';
part 'db_surfint.dart';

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
        db.dispose();
        throw const InvalidLogbook();
      }
      _ensureSyncTable(db); // fingerprints per device
      _ensureLastWriteTriggers(db); // UTC last-write stamp
    }
    final inst = DivemateDb._(db);
    // Persist avg depth (exportable) and SAC (own column) where missing.
    if (!readOnly) {
      inst.fillMissingAvgDepth();
      inst.fillMissingTemps();
      inst.fillMissingSac();
    }
    return inst;
  }

  /// Creates a new empty DiveMate database at [path] (with one diver).
  factory DivemateDb.createEmpty(String path) {
    final db = openSqlite(path, create: true);
    _createSchema(db);
    _ensureSyncTable(db);
    _ensureLastWriteTriggers(db);
    return DivemateDb._(db);
  }

  void close() => _db.dispose();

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

  /// Whether a table exists (Pandive tables aren't in external read-only .ddb files).
  bool _hasTable(String name) => _db
      .select("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", [name])
      .isNotEmpty;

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
    db.dispose();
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
