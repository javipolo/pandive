part of '../divemate_db.dart';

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
        rating: _int(r['Rating']),
        diveCount: diveCount,
        tags: tags,
      );

  /// Dive sites with the owner's dive count, most visited first.
  List<DiveSite> listSites() {
    // PandiveSiteTag only exists in our own DBs (not in external read-only .ddb files).
    final tagsCol = _hasTable('PandiveSiteTag')
        ? "(SELECT GROUP_CONCAT(T.Name, char(10)) FROM PandiveSiteTag S "
            'JOIN PandiveTag T ON T.Id = S.TagId WHERE S.PlaceId = P.ID)'
        : 'NULL';
    final rows = _db.select(
      'SELECT $_siteCols, '
      '       (SELECT COUNT(*) FROM Logbook L '
      '        WHERE L.PlaceID = P.ID AND ${_live('L')}) AS dives, '
      '       $tagsCol AS tags '
      'FROM Place P '
      'ORDER BY dives DESC, P.Place COLLATE NOCASE',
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

  /// Creates a site. Its position is stored in [coordStyle] (default: the
  /// logbook's).
  int createSite(SiteDraft site, {CoordStyle? coordStyle}) {
    final cols = {
      ..._siteColumns(site, coordStyle),
      'UUID': _uuid(),
      'Updated': _nowStamp(),
    };
    _db.execute(
        'INSERT INTO Place (${cols.keys.join(', ')}) '
        'VALUES (${List.filled(cols.length, '?').join(', ')})',
        [...cols.values]);
    final id = _db.lastInsertRowId;
    _unlinkSite(id); // SQLite may reuse an ID that dives still refer to
    return id;
  }

  /// Saves [site] over site [id], writing only what differs from what's stored.
  /// A new name or country also goes to the dives already logged there.
  void updateSite(int id, SiteDraft site) => inTransaction(() {
        final stored = getSite(id);
        if (stored == null) return;
        final before = _siteColumns(SiteDraft.of(stored));
        final changed = {
          for (final e in _siteColumns(site).entries)
            if (e.value != before[e.key]) e.key: e.value,
        };
        _updateColumns('Place', 'ID', id, changed);
        _updateColumns('Logbook', 'PlaceID', id, {
          for (final c in const ['Place', 'Country'])
            if (changed.containsKey(c)) c: changed[c],
        });
      });

  void _updateColumns(
      String table, String key, int id, Map<String, Object?> columns) {
    if (columns.isEmpty) return;
    _db.execute(
        'UPDATE $table SET ${[for (final c in columns.keys) '$c = ?, '].join()}'
        'Updated = ? WHERE $key = ?',
        [...columns.values, _nowStamp(), id]);
  }

  Map<String, Object?> _siteColumns(SiteDraft s, [CoordStyle? style]) {
    style ??= coordStyle;
    return {
      'Place': s.name,
      'Country': s.country,
      'WaterName': s.waterName,
      'Region': s.region,
      'Lat': _coordOut(s.lat, isLat: true, style: style),
      'Lon': _coordOut(s.lon, isLat: false, style: style),
    };
  }

  /// Deletes a site. Its dives keep the name of the place as text.
  void deleteSite(int id) => inTransaction(() {
        _unlinkSite(id);
        _db.execute('DELETE FROM Place WHERE ID=?', [id]);
      });

  void _unlinkSite(int id) {
    _updateColumns('Logbook', 'PlaceID', id, {'PlaceID': null});
    _db.execute('DELETE FROM PandiveSiteTag WHERE PlaceId = ?', [id]);
  }

  List<Dive> listDivesBySite(int placeId) =>
      _divesWhere('L.PlaceID = ?', [placeId]);

  /// Deletes sites that no dive refers to, not even one in the trash (it can
  /// still be restored) or another diver's. Returns how many.
  int purgeUnusedSites() {
    _db.execute('DELETE FROM Place WHERE ID NOT IN '
        '(SELECT PlaceID FROM Logbook WHERE PlaceID IS NOT NULL)');
    return _db.updatedRows;
  }

  /// Logs dive [diveId] at the site called [name], creating it if needed.
  void setDivePlace(int diveId, String name,
          {String? country, double? lat, double? lon}) =>
      updateDive(diveId, {
        'PlaceID': findOrCreateSite(name, country: country, lat: lat, lon: lon),
        'Place': name,
        'Country': country,
      });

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
        SiteDraft(name: name.trim(), country: country, lat: lat, lon: lon),
        coordStyle: coordStyle);
  }
}
