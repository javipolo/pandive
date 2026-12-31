part of '../divemate_db.dart';

// Pandive's own tables and columns on top of the DiveMate schema (see
// db_create.dart for that one). DiveMate and divemate-cli ignore them.

const _pandiveTables = <String>[
  // Download fingerprint per dive computer.
  'PandiveSync (DeviceId TEXT PRIMARY KEY, Fingerprint TEXT, Updated TEXT)',
  // "My cylinders": reusable size + material presets.
  'PandiveTankPreset (Id INTEGER PRIMARY KEY AUTOINCREMENT, Name TEXT, '
      'Litres REAL, Material INTEGER)',
  // Reusable tags + per-dive link.
  'PandiveTag (Id INTEGER PRIMARY KEY AUTOINCREMENT, Name TEXT)',
  'PandiveDiveTag (DiveId INTEGER, TagId INTEGER, PRIMARY KEY (DiveId, TagId))',
  // Per-site tags (Place): that site's dives inherit them at read time (see
  // effectiveTagsForDive / diveIdsWithTag / listDivesByTag).
  'PandiveSiteTag (PlaceId INTEGER, TagId INTEGER, '
      'PRIMARY KEY (PlaceId, TagId))',
  // Dive types + their cylinder template + their tags, inherited by the dives
  // of that type (Logbook.Divetype = type name) like the site tags.
  'PandiveDiveType (Id INTEGER PRIMARY KEY AUTOINCREMENT, Name TEXT)',
  'PandiveDiveTypeTank (Id INTEGER PRIMARY KEY AUTOINCREMENT, TypeId INTEGER, '
      'Litres REAL, Material INTEGER, SortOrd INTEGER)',
  'PandiveDiveTypeTag (TypeId INTEGER, TagId INTEGER, '
      'PRIMARY KEY (TypeId, TagId))',
  // Saved dive computers (reconnect by MAC without rescanning).
  'PandiveComputer (Address TEXT PRIMARY KEY, Name TEXT, Vendor TEXT, '
      'Product TEXT, Updated TEXT)',
  // Gas index per sample (JSON array), for downloads with gas switches.
  'PandiveGas (DiveId INTEGER PRIMARY KEY, Json TEXT)',
  // Extra per-sample parameters (ppo2/cns/pressure/rbt) as JSON arrays.
  'PandiveSampleExtra (DiveId INTEGER PRIMARY KEY, Json TEXT)',
  // Documents (certifications, insurance…): metadata, the image is on disk.
  'PandiveDocument (Id INTEGER PRIMARY KEY AUTOINCREMENT, Title TEXT, '
      'Notes TEXT, Expires INTEGER, ExpiryDate TEXT, FileName TEXT, '
      'Created TEXT, Updated TEXT)',
  // Trips: group dives (Logbook.PandiveTripId) + trip buddies.
  'PandiveTrip (Id INTEGER PRIMARY KEY AUTOINCREMENT, Name TEXT, Notes TEXT, '
      'Updated TEXT)',
  'PandiveTripBuddy (TripId INTEGER, BuddyId INTEGER, '
      'PRIMARY KEY (TripId, BuddyId))',
  // Ports (name + GPS): trip departure/arrival and, optionally, per dive.
  'PandivePort (Id INTEGER PRIMARY KEY AUTOINCREMENT, Name TEXT, Lat REAL, '
      'Lon REAL, Updated TEXT)',
];

/// Columns added to a table after it was first created, in our own tables or
/// in DiveMate's Logbook. New ones go at the end.
const _pandiveColumns = <(String table, String column, String type)>[
  ('PandiveDiveTypeTank', 'Name', 'TEXT'),
  ('Logbook', 'PandiveSac', 'REAL'), // l/min; DiveMate doesn't store it
  ('Logbook', 'PandiveAvgTemp', 'REAL'), // Watertemp has the minimum
  ('Logbook', 'PandiveFp', 'TEXT'), // dive computer fingerprint
  ('PandiveDocument', 'SortOrd', 'INTEGER'), // manual order
  ('Logbook', 'PandiveTripId', 'INTEGER'),
  ('PandiveTrip', 'DeparturePortId', 'INTEGER'),
  ('PandiveTrip', 'ArrivalPortId', 'INTEGER'),
  ('Logbook', 'PandivePortId', 'INTEGER'),
  ('PandiveDiveType', 'Notes', 'TEXT'),
  ('Logbook', 'PandiveUndersuit', 'TEXT'), // DiveMate only has the suit
  ('Logbook', 'PandiveGearAuto', 'INTEGER'), // 1: gear repeated, not entered
];

/// Creates the tables and columns that [db] lacks.
void _ensurePandiveSchema(CommonDatabase db) {
  for (final table in _pandiveTables) {
    db.execute('CREATE TABLE IF NOT EXISTS $table');
  }
  for (final (table, column, type) in _pandiveColumns) {
    if (!_columnsOf(db, table).contains(column)) {
      db.execute('ALTER TABLE $table ADD COLUMN $column $type');
    }
  }
}

Set<String> _columnsOf(CommonDatabase db, String table) => {
      for (final r in db.select('SELECT name FROM pragma_table_info(?)', [table]))
        r['name'] as String,
    };

/// A .ddb opened read-only may be an original DiveMate file, or one written by
/// an older Pandive: reads check that what they need is there.
extension _SchemaChecks on DivemateDb {
  bool _hasTable(String name) => _db.select(
      "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",
      [name]).isNotEmpty;

  bool _hasColumn(String table, String column) => _db.select(
      'SELECT 1 FROM pragma_table_info(?) WHERE name = ?',
      [table, column]).isNotEmpty;

  /// [column] of dive [id], or null if this file doesn't have that column.
  Object? _logbookValue(int id, String column) {
    if (!_hasColumn('Logbook', column)) return null;
    final r = _db.select('SELECT $column v FROM Logbook WHERE ID = ?', [id]);
    return r.isEmpty ? null : r.first['v'];
  }
}
