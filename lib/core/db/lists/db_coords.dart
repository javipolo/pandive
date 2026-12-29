part of '../divemate_db.dart';

/// Coordinate style of the sites (`Place.Lat`/`Lon`). DiveMate stores DMS
/// text, Pandive decimal degrees; both are read, and writes follow the style
/// the logbook already uses so a DiveMate logbook stays readable by DiveMate.
extension DivemateDbCoords on DivemateDb {
  /// How many sites store their coordinates in each style (sites without
  /// coordinates, or unreadable ones, aren't counted).
  Map<CoordStyle, int> coordStyleCounts() {
    final counts = {for (final s in CoordStyle.values) s: 0};
    for (final r in _db.select('SELECT Lat FROM Place')) {
      final style = coordStyleOf(r['Lat']);
      if (style != null) counts[style] = counts[style]! + 1;
    }
    return counts;
  }

  /// The style this logbook writes coordinates in: the one most of its sites
  /// use; decimal when it has none (or on a tie).
  CoordStyle get coordStyle {
    final c = coordStyleCounts();
    return c[CoordStyle.dms]! > c[CoordStyle.decimal]!
        ? CoordStyle.dms
        : CoordStyle.decimal;
  }

  /// A Lat/Lon value to write (number or text in any style) as text in
  /// [style] (default: the logbook's). Null if empty or unreadable.
  String? _coordOut(Object? v, {required bool isLat, CoordStyle? style}) =>
      formatCoord(isLat ? parseLat(v) : parseLon(v),
          isLat: isLat, style: style ?? coordStyle);

  /// Rewrites every site's coordinates in [to]. Sites already in [to], or
  /// without coordinates, are left alone, except that converting to decimal
  /// empties DiveMate's "no coordinates" marker (DMS text out of range), so
  /// it doesn't keep the logbook looking like DMS. Returns how many changed.
  int convertCoordinates(CoordStyle to) => inTransaction(() {
        final now = _nowStamp();
        var changed = 0;
        for (final r in _db.select('SELECT ID, Lat, Lon FROM Place')) {
          final la = parseLat(r['Lat']), lo = parseLon(r['Lon']);
          final String? lat, lon;
          if (la != null && lo != null) {
            lat = formatCoord(la, isLat: true, style: to);
            lon = formatCoord(lo, isLat: false, style: to);
          } else if (to == CoordStyle.decimal &&
              '${r['Lat'] ?? ''}${r['Lon'] ?? ''}'.contains('°')) {
            lat = lon = null;
          } else {
            continue;
          }
          if (lat == r['Lat'] && lon == r['Lon']) continue;
          _db.execute('UPDATE Place SET Lat=?, Lon=?, Updated=? WHERE ID=?',
              [lat, lon, now, r['ID']]);
          changed++;
        }
        return changed;
      });
}
