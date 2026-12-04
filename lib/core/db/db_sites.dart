part of 'divemate_db.dart';

/// Dive sites (Place table). Fields used: name, country, stretch of
/// water (WaterName), region, lat/lon, difficulty, rating.
extension DivemateDbSites on DivemateDb {
  static const _siteCols =
      'ID, Place, Country, WaterName, Region, Lat, Lon, Difficulty, Rating, MaxDepth';

  DiveSite _siteFromRow(Row r) => DiveSite(
        id: r['ID'] as int,
        name: _str(r['Place']),
        country: _str(r['Country']),
        region: _str(r['Region']),
        waterName: _str(r['WaterName']),
        lat: parseLat(r['Lat']),
        lon: parseLon(r['Lon']),
        maxDepth: _num(r['MaxDepth']),
        difficulty: _str(r['Difficulty']),
        rating: r['Rating'] as int?,
      );

  DiveSite? getSite(int id) {
    final rows = _db.select('SELECT $_siteCols FROM Place WHERE ID=?', [id]);
    return rows.isEmpty ? null : _siteFromRow(rows.first);
  }

  static const _siteEditable = {
    'Place', 'Country', 'WaterName', 'Region', 'Lat', 'Lon', 'Difficulty', 'Rating',
  };

  void updateSite(int id, Map<String, Object?> fields) {
    final cols = fields.keys.where(_siteEditable.contains).toList();
    if (cols.isEmpty) return;
    fields = _withStoredCoords(fields);
    final sets = [for (final c in cols) '$c = ?', 'Updated = ?'];
    final params = <Object?>[for (final c in cols) fields[c], _nowStamp(), id];
    _db.execute('UPDATE Place SET ${sets.join(', ')} WHERE ID=?', params);
    // Propagates name/country to the dives already logged at this site.
    if (fields.containsKey('Place') || fields.containsKey('Country')) {
      _db.execute(
        'UPDATE Logbook SET Place=?, Country=?, Updated=? WHERE PlaceID=?',
        [fields['Place'], fields['Country'], _nowStamp(), id],
      );
    }
  }

  void deleteSite(int id) => _db.execute('DELETE FROM Place WHERE ID=?', [id]);

  /// Deletes sites without any (owner) dive. Returns how many.
  int purgeUnusedSites() {
    final unused = [for (final s in listSites()) if (s.diveCount == 0) s.id];
    for (final id in unused) {
      deleteSite(id);
    }
    return unused.length;
  }

  /// [fields] with Lat/Lon (number or text in any style) as text in [style]
  /// (default: the logbook's).
  Map<String, Object?> _withStoredCoords(Map<String, Object?> fields,
      {CoordStyle? style}) {
    style ??= coordStyle;
    return {
      ...fields,
      if (fields.containsKey('Lat'))
        'Lat': _coordOut(fields['Lat'], isLat: true, style: style),
      if (fields.containsKey('Lon'))
        'Lon': _coordOut(fields['Lon'], isLat: false, style: style),
    };
  }

  /// Creates a site. Lat/Lon are stored in [coordStyle] (default: the
  /// logbook's).
  int createSite(Map<String, Object?> fields, {CoordStyle? coordStyle}) {
    fields = _withStoredCoords(fields, style: coordStyle);
    _db.execute(
      'INSERT INTO Place (Place, Country, WaterName, Region, Lat, Lon, '
      'Difficulty, Rating, UUID, Updated) VALUES (?,?,?,?,?,?,?,?,?,?)',
      [
        fields['Place'], fields['Country'], fields['WaterName'],
        fields['Region'], fields['Lat'], fields['Lon'], fields['Difficulty'],
        fields['Rating'], _uuid(), _nowStamp(),
      ],
    );
    return _db.lastInsertRowId;
  }

  /// Finds a site by name (+optional country) or creates it. Returns its ID. If
  /// it exists without coordinates and [lat]/[lon] are given, fills them in (doesn't
  /// overwrite existing ones). [coordStyle] overrides the logbook's style
  /// (e.g. an export copying the source logbook's).
  int findOrCreateSite(String name,
      {String? country, double? lat, double? lon, CoordStyle? coordStyle}) {
    final rows = _db.select(
      'SELECT ID, Lat, Lon FROM Place WHERE Place = ? COLLATE NOCASE '
      "AND IFNULL(Country,'') = IFNULL(?, '')",
      [name.trim(), country],
    );
    if (rows.isNotEmpty) {
      final id = rows.first['ID'] as int;
      final hasCoords = parseLat(rows.first['Lat']) != null &&
          parseLon(rows.first['Lon']) != null;
      if (!hasCoords && lat != null && lon != null) {
        _db.execute('UPDATE Place SET Lat=?, Lon=?, Updated=? WHERE ID=?', [
          _coordOut(lat, isLat: true, style: coordStyle),
          _coordOut(lon, isLat: false, style: coordStyle),
          _nowStamp(),
          id,
        ]);
      }
      return id;
    }
    return createSite(
        {'Place': name.trim(), 'Country': country, 'Lat': lat, 'Lon': lon},
        coordStyle: coordStyle);
  }
}
