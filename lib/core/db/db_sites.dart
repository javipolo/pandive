part of 'divemate_db.dart';

/// Dive sites (Place table). Fields used: name, country, stretch of
/// water (WaterName), region, lat/lon, difficulty, rating.
extension DivemateDbSites on DivemateDb {
  static const _siteCols = 'P.ID, P.Place, P.Country, P.WaterName, P.Region, '
      'P.Lat, P.Lon, P.Difficulty, P.Rating, P.MaxDepth';

  DiveSite _siteFromRow(Row r,
          {int diveCount = 0, List<String> tags = const []}) =>
      DiveSite(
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
        diveCount: diveCount,
        tags: tags,
      );

  /// Dive sites with the owner's dive count, most visited first.
  List<DiveSite> listSites() {
    final owner = ownerId;
    final diveFilter = StringBuffer('(L.Status IS NULL OR L.Status != 2)');
    final params = <Object?>[];
    if (owner != null) {
      diveFilter.write(' AND L.DiverID = ?');
      params.add(owner);
    }
    // PandiveSiteTag only exists in our own DBs (not in external read-only .ddb files).
    final tagsCol = _hasTable('PandiveSiteTag')
        ? "(SELECT GROUP_CONCAT(T.Name, char(10)) FROM PandiveSiteTag S "
            'JOIN PandiveTag T ON T.Id = S.TagId WHERE S.PlaceId = P.ID)'
        : 'NULL';
    final rows = _db.select(
      'SELECT $_siteCols, '
      '       (SELECT COUNT(*) FROM Logbook L '
      '        WHERE L.PlaceID = P.ID AND $diveFilter) AS dives, '
      '       $tagsCol AS tags '
      'FROM Place P '
      'ORDER BY dives DESC, P.Place COLLATE NOCASE',
      params,
    );
    return [
      for (final r in rows)
        _siteFromRow(r,
            diveCount: (r['dives'] as int?) ?? 0,
            tags: _str(r['tags'])?.split('\n') ?? const []),
    ];
  }

  DiveSite? getSite(int id) {
    final rows = _db.select('SELECT $_siteCols FROM Place P WHERE P.ID=?', [id]);
    return rows.isEmpty ? null : _siteFromRow(rows.first);
  }

  static const _siteEditable = {
    'Place', 'Country', 'WaterName', 'Region', 'Lat', 'Lon', 'Difficulty', 'Rating',
  };

  /// Updates the given columns of a site; the ones not in [fields] keep their
  /// value (a null value clears the column).
  void updateSite(int id, Map<String, Object?> fields) {
    final cols = fields.keys.where(_siteEditable.contains).toList();
    if (cols.isEmpty) return;
    fields = _withStoredCoords(fields);
    final sets = [for (final c in cols) '$c = ?', 'Updated = ?'];
    final params = <Object?>[for (final c in cols) fields[c], _nowStamp(), id];
    _db.execute('UPDATE Place SET ${sets.join(', ')} WHERE ID=?', params);
    // Propagates name/country to the dives already logged at this site: only
    // the ones given, an absent key means "unchanged".
    final copied = [
      for (final c in const ['Place', 'Country'])
        if (fields.containsKey(c)) c,
    ];
    if (copied.isNotEmpty) {
      _db.execute(
        'UPDATE Logbook SET ${[for (final c in copied) '$c=?'].join(', ')}, '
        'Updated=? WHERE PlaceID=?',
        [for (final c in copied) fields[c], _nowStamp(), id],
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
