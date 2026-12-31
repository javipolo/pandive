part of '../divemate_db.dart';

// Library helpers (accessible from all parts).

/// Columns editable from the UI (allowlist: avoids touching profiles, IDs,
/// sync fields, etc.).
const _editableColumns = {
  'Comments', 'Rating', 'Buddy', 'Divemaster', 'Divetype', 'Weight',
  'Divesuit', 'PandiveUndersuit', 'PandiveGearAuto',
  'Place', 'Country', 'PlaceID', 'BuddyIDs',
  // All scalar fields editable by hand (the profile is NOT edited).
  'Depth', 'DepthAvg', 'Divetime', 'Watertemp', 'Airtemp', 'Surfint',
  'PresS', 'PresE', 'Divedate', 'Entrytime', 'Computer',
};

/// SQL conditions that keep each query to the owner's dives. [alias] is the
/// name Logbook has in the query.
extension _DiveFilters on DivemateDb {
  /// The owner's dives, trash included.
  String _ofOwner([String alias = 'Logbook']) =>
      ownerId == null ? '1' : '$alias.DiverID = $ownerId';

  /// The owner's dives that aren't in the trash (Status 2). What every list,
  /// count and calculation works on.
  String _live([String alias = 'Logbook']) =>
      '($alias.Status IS NULL OR $alias.Status != 2) AND ${_ofOwner(alias)}';
}

extension _Rows on DivemateDb {
  /// Inserts a row and returns its ID.
  int _insertRow(String table, Map<String, Object?> columns) {
    _db.execute(
        'INSERT INTO $table (${columns.keys.join(', ')}) '
        'VALUES (${List.filled(columns.length, '?').join(', ')})',
        [...columns.values]);
    return _db.lastInsertRowId;
  }

  /// Writes [columns] and the `Updated` stamp in the rows whose [key] is [id];
  /// nothing if there are none.
  void _updateColumns(
      String table, String key, int id, Map<String, Object?> columns) {
    if (columns.isEmpty) return;
    _db.execute(
        'UPDATE $table SET ${[for (final c in columns.keys) '$c = ?, '].join()}'
        'Updated = ? WHERE $key = ?',
        [...columns.values, _nowStamp(), id]);
  }
}

/// Shown for a buddy without a name.
const _noName = '—';

/// Display name of a Buddy row (FirstName, LastName).
String _buddyName(Row r) {
  final name = [_str(r['FirstName']), _str(r['LastName'])].nonNulls.join(' ');
  return name.isEmpty ? _noName : name;
}

/// The IDs in a Logbook.BuddyIDs value ("3,8").
List<int> _parseIds(Object? csv) => [
      for (final id in (_str(csv) ?? '').split(',')) ?int.tryParse(id.trim()),
    ];

Tag _tagFromRow(Row r) => Tag(id: r['Id'] as int, name: _str(r['Name']) ?? '');

Dive _diveFromRow(Row r) {
  return Dive(
    id: r['ID'] as int,
    number: _int(r['Number']),
    date: _parseDate(_str(r['Divedate']), _str(r['Entrytime'])),
    place: _str(r['Place']),
    country: _str(r['Country']),
    placeId: _int(r['PlaceID']),
    durationMin: _num(r['Divetime']),
    maxDepth: _num(r['Depth']),
    avgDepth: _num(r['DepthAvg']),
    waterTemp: _temp(r['Watertemp']),
    airTemp: _temp(r['Airtemp']),
    pressureStart: _num(r['PresS']),
    pressureEnd: _num(r['PresE']),
    weight: _num(r['Weight']),
    suit: _str(r['Divesuit']),
    undersuit: _str(r['PandiveUndersuit']),
    gearRepeated: _int(r['PandiveGearAuto']) == 1,
    rating: _int(r['Rating']),
    computer: _str(r['Computer']),
    buddy: _str(r['Buddy']),
    diveMaster: _str(r['Divemaster']),
    diveType: _str(r['Divetype']),
    comments: _str(r['Comments']),
    surfaceInterval: _str(r['Surfint']),
    profileInterval: _int(r['ProfileInt']),
    deco: switch (_int(r['Deco'])) { null => null, final v => v == 1 },
    o2: _num(r['O2']),
  );
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

double? _num(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

/// Whole number of a column of any stored type: SQLite's column types are only a
/// preference, so other programs' files may hold '' or 4.0 in an integer one.
int? _int(Object? v) => _num(v)?.round();

/// Cylinder material <-> integer (Tank.Tanktype): 1=aluminium, 2=steel.
TankMaterial? _materialFromInt(int? v) => switch (v) {
      1 => TankMaterial.aluminium,
      2 => TankMaterial.steel,
      _ => null,
    };

int? _materialToInt(TankMaterial? m) => switch (m) {
      TankMaterial.aluminium => 1,
      TankMaterial.steel => 2,
      null => null,
    };

/// Temperature, discarding sentinels/implausible values (e.g. -300 °C).
double? _temp(Object? v) {
  final t = _num(v);
  if (t == null || t <= -50 || t >= 60) return null;
  return t;
}

/// Timestamp in DiveMate format: YYYY-MM-DDTHH:MM:SS (local time).
String _nowStamp() {
  final n = DateTime.now();
  return '${_sqlDate(n)}T'
      '${_two(n.hour)}:${_two(n.minute)}:${_two(n.second)}';
}

/// UUID v4 (no external dependency).
String _uuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // version 4
  b[8] = (b[8] & 0x3f) | 0x80; // variante
  String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
  return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-'
      '${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
}

/// [d] as stored in Divedate: "YYYY-MM-DD".
String _sqlDate(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// [d] as stored in Entrytime: "HH:MM:00".
String _sqlTime(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}:00';

String _two(int v) => v.toString().padLeft(2, '0');

double? _avg(Iterable<double> xs) =>
    xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;

double? _min(Iterable<double> xs) => xs.isEmpty ? null : xs.reduce(min);

/// Divedate = "YYYY-MM-DD", Entrytime = "HH:MM" (or "HH:MM:SS").
DateTime? _parseDate(String? date, String? time) {
  if (date == null || date.isEmpty) return null;
  final d = DateTime.tryParse(date);
  if (d == null) return null;
  if (time != null && time.isNotEmpty) {
    final parts = time.split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return DateTime(d.year, d.month, d.day, h, m);
  }
  return d;
}
