part of 'divemate_db.dart';

/// Copies dives from another .ddb into this one. The one way to do it, for
/// importing and for exporting.
extension DivemateDbCopy on DivemateDb {
  /// What a dive carries besides its date, site, buddies and port (which need
  /// translating between logbooks). Left out on purpose: IDs and sync fields.
  static const _dataColumns = [
    'Divetime', 'Surfint', 'Comments', 'Depth', 'DepthAvg', 'PresS', 'PresE',
    'PresW', 'Weight', 'Airtemp', 'Watertemp', 'O2', 'MaxPPO2', 'Rating',
    'Computer', 'Water', 'VisHor', 'UWCurrent', 'Entry', 'Divesuit', 'Deco',
    'UTCoffset', 'Tanksize', 'Tanktype', 'Waves', 'Boat', 'Weather',
    'Divetype', 'Divemaster', 'AvgHR', 'MaxHR', 'MinHR', 'MinSkinTemp',
    'MaxSkinTemp', 'EquipWeight', 'PandiveAvgTemp', 'PandiveSac', //
  ];
  static const _profileColumns = [
    'ProfileInt', 'Profile', 'Profile2', 'Profile3', 'Profile4', 'Profile10', //
  ];
  static const _tankColumns = [
    'TankID', 'SortOrd', 'Tanktype', 'Tanksize', 'PresS', 'PresE', 'PresW',
    'O2', 'He', 'SupplyType', 'Weight', 'Name', 'DivePhase', 'BreathingTime', //
  ];

  /// Copies dive [id] of [source]: data, site with coordinates, port, buddies,
  /// cylinders, own tags and, with [withProfile], the profile and what the
  /// computer recorded along it. [number] defaults to the next one. Returns
  /// the new ID, or null if the dive has no date.
  int? copyDiveFrom(DivemateDb source, int id,
      {int? number, bool withProfile = true}) {
    final dive = source.getDive(id);
    final when = dive?.date;
    if (dive == null || when == null) return null;
    return inTransaction(() {
      final (placeId, place, country) = _copySite(source, dive);
      final buddies = [
        for (final b in source.diveBuddies(id))
          if (b.name != _noName) b.name,
      ];
      final newId = createDive(
        dateTime: when,
        number: number,
        placeId: placeId,
        place: place,
        country: country,
        // The text may name buddies that aren't linked (old DiveMate dives).
        buddy: dive.buddy ?? (buddies.isEmpty ? null : buddies.join(', ')),
        buddyIds: buddies.isEmpty
            ? null
            : buddies.map(findOrCreateBuddy).join(','),
      );
      _copyColumns(source, 'Logbook', 'ID', id, newId,
          [..._dataColumns, if (withProfile) ..._profileColumns]);
      _copyTanks(source, id, newId);
      setDivePort(newId, copyPort(source.portForDive(id)));
      setDiveTags(newId, [
        for (final t in source.tagsForDive(id))
          Tag(id: findOrCreateTag(t.name), name: t.name),
      ]);
      if (withProfile) {
        for (final table in const ['PandiveGas', 'PandiveSampleExtra']) {
          _copySampleJson(source, table, id, newId);
        }
      }
      return newId;
    });
  }

  /// The same port (by name, with its position) here; null for null.
  int? copyPort(Port? p) =>
      p == null ? null : findOrCreatePort(p.name, lat: p.lat, lon: p.lon);

  (int? id, String? name, String? country) _copySite(
      DivemateDb source, Dive dive) {
    final site = dive.placeId == null ? null : source.getSite(dive.placeId!);
    final name = site?.name ?? dive.place;
    final country = site?.country ?? dive.country;
    if (name == null) return (null, null, country);
    final id = findOrCreateSite(name,
        country: country,
        lat: site?.lat,
        lon: site?.lon,
        // Without coordinates yet there's no style to follow: the source's.
        coordStyle: _hasCoordStyle ? null : source.coordStyle);
    return (id, name, country);
  }

  bool get _hasCoordStyle => coordStyleCounts().values.any((n) => n > 0);

  /// Copies [columns] (those both files have) of row [from] over row [to].
  void _copyColumns(DivemateDb source, String table, String key, int from,
      int to, List<String> columns) {
    final cols = _sharedColumns(source, table, columns);
    final row = source._db.select(
        'SELECT ${cols.join(', ')} FROM $table WHERE $key = ?', [from]).single;
    _db.execute(
        'UPDATE $table SET ${cols.map((c) => '$c = ?').join(', ')} '
        'WHERE $key = ?',
        [...row.values, to]);
  }

  void _copyTanks(DivemateDb source, int from, int to) {
    final cols = _sharedColumns(source, 'Tank', _tankColumns);
    for (final row in source._db.select(
        'SELECT ${cols.join(', ')} FROM Tank WHERE LogID = ? '
        'ORDER BY SortOrd, TankID',
        [from])) {
      _db.execute(
          'INSERT INTO Tank (LogID, UUID, Updated, ${cols.join(', ')}) '
          'VALUES (?, ?, ?${', ?' * cols.length})',
          [to, _uuid(), _nowStamp(), ...row.values]);
    }
  }

  void _copySampleJson(DivemateDb source, String table, int from, int to) {
    if (!source._hasTable(table)) return;
    for (final row in source._db
        .select('SELECT Json FROM $table WHERE DiveId = ?', [from])) {
      _db.execute('INSERT OR REPLACE INTO $table (DiveId, Json) VALUES (?, ?)',
          [to, row['Json']]);
    }
  }

  List<String> _sharedColumns(
      DivemateDb source, String table, List<String> columns) {
    final both = _columnsOf(_db, table)
        .intersection(_columnsOf(source._db, table));
    return columns.where(both.contains).toList();
  }
}
