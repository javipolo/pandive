/// Access layer for the DiveMate database (.ddb, SQLite).
///
/// Pandive uses the same format as DiveMate (no migration). Opens the file and
/// exposes queries/writes over the subset of columns the app uses.
/// The implementation is split into `part`s: reads, profile, stats and writes.
library;

import 'dart:convert';
import 'dart:math';

import 'package:sqlite3/common.dart';

import 'package:pandive/core/db/open/sqlite_open.dart';

import 'package:pandive/core/geo/coords.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/gas_consumption.dart';
import 'package:pandive/core/surface_interval.dart';
import 'package:pandive/core/text/collate.dart';
import 'package:pandive/core/wall_clock.dart';

part 'dives/db_queries.dart';
part 'dives/db_profile.dart';
part 'dives/db_stats.dart';
part 'dives/db_writes.dart';
part 'dives/db_dive_draft.dart';
part 'dives/db_gear.dart';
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

  /// Read-only files may lack our gear columns.
  late final bool _hasGearColumns = _hasColumn('Logbook', 'PandiveGearAuto');

  DivemateDb._(this._db) {
    _db.createCollation(name: 'SAMENAME', function: _compareNames);
  }

  /// Equality of names in SQL ("= ? COLLATE SAMENAME"), ignoring case as Dart's
  /// toLowerCase does: SQLite's NOCASE only knows A-Z, so Òscar and òscar were
  /// two. Only for queries: other programs couldn't open a schema that uses it.
  static int _compareNames(String? a, String? b) =>
      (a ?? '').toLowerCase().compareTo((b ?? '').toLowerCase());

  /// Opens the logbook at [path]. Throws [InvalidLogbook], without touching the
  /// file, if it isn't one. Unless [readOnly], adds Pandive's tables, columns
  /// and triggers and fills in missing derived figures, which can move
  /// [DivemateDbMeta.lastWriteUtc]. A [readOnly] one from DiveMate lacks Pandive's
  /// tables: dives, sites, buddies, trips, ports, tags and dive types read as
  /// empty where they need them; the rest (presets, documents, computers,
  /// fingerprints) is only for the app's own logbook.
  factory DivemateDb.open(String path, {bool readOnly = false}) {
    final db = openSqlite(path, readOnly: readOnly);
    try {
      if (!_isLogbook(db)) throw const InvalidLogbook();
      final inst = DivemateDb._(db);
      if (!readOnly) {
        _ensurePandiveSchema(db);
        _ensureLastWriteTriggers(db); // UTC last-write stamp
        inst.fillMissingFigures();
      }
      return inst;
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  /// Creates a new empty DiveMate database at [path] (with one diver).
  factory DivemateDb.createEmpty(String path) {
    final db = openSqlite(path, create: true);
    try {
      _createSchema(db);
      _ensurePandiveSchema(db);
      _ensureLastWriteTriggers(db);
      return DivemateDb._(db);
    } catch (_) {
      db.close();
      rethrow;
    }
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
      // SQLite already rolls back by itself on some errors (disk full, I/O):
      // another ROLLBACK would fail and hide the real one.
      if (!_db.autocommit) _db.execute('ROLLBACK');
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
void checkLogbookFile(String path) =>
    DivemateDb.open(path, readOnly: true).close();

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
