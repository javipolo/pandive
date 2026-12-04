/// Geographic coordinates as stored in the `.ddb` (`Place.Lat`/`Lon`, TEXT).
/// DiveMate writes degrees-minutes-seconds (`41°43'18.84"N`); Pandive used to
/// write decimal degrees (`41.721900`). Reading accepts both (and degrees +
/// decimal minutes); writing uses the style the logbook already has.
library;

/// How a logbook stores its coordinates.
enum CoordStyle {
  /// Decimal degrees with sign: `41.721900`, `-2.939192`.
  decimal,

  /// DiveMate's degrees-minutes-seconds: `41°43'18.84"N`, `2°56'21.09"W`.
  dms,
}

final _numRe = RegExp(r'\d+(?:[.,]\d+)?');
final _hemiRe = RegExp(r'[NSEWnsew]');

/// The coordinate in [v] as signed decimal degrees, or null if empty or not
/// a coordinate. Accepts a number, decimal text (`-2.5`, `41,72`), DMS
/// (`41°43'18.84"N`), degrees + minutes (`41°43.314'N`), with the hemisphere
/// as a letter (before or after) or as a sign.
double? parseCoord(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  final nums = [
    for (final m in _numRe.allMatches(s))
      double.parse(m.group(0)!.replaceAll(',', '.')),
  ];
  if (nums.isEmpty || nums.length > 3) return null;
  final mins = nums.length > 1 ? nums[1] : 0.0;
  final secs = nums.length > 2 ? nums[2] : 0.0;
  if (mins >= 60 || secs >= 60) return null;
  final abs = nums[0] + mins / 60 + secs / 3600;
  final hemi = _hemiRe.firstMatch(s)?.group(0)?.toUpperCase();
  final negative = s.startsWith('-') || hemi == 'S' || hemi == 'W';
  return negative ? -abs : abs;
}

/// A latitude: [parseCoord] within ±90, else null. DiveMate marks "no
/// coordinates" with an impossible `189°60'0.00"N` / `170°00'0.00"W`.
double? parseLat(Object? v) => _inRange(parseCoord(v), 90);

/// A longitude: [parseCoord] within ±180, else null.
double? parseLon(Object? v) => _inRange(parseCoord(v), 180);

double? _inRange(double? v, double limit) =>
    (v != null && v.abs() <= limit) ? v : null;

/// The style of a stored latitude: null if it is empty or not a valid one.
CoordStyle? coordStyleOf(Object? v) {
  if (parseLat(v) == null) return null;
  return v is String && v.contains('°') ? CoordStyle.dms : CoordStyle.decimal;
}

/// [value] (decimal degrees) as text in [style]; [isLat] picks N/S or E/W.
/// Null for null or out of range (|lat| > 90, |lon| > 180).
String? formatCoord(double? value, {required bool isLat, required CoordStyle style}) {
  if (value == null || value.isNaN) return null;
  if (value.abs() > (isLat ? 90 : 180)) return null;
  if (style == CoordStyle.decimal) return value.toStringAsFixed(6);
  // In hundredths of a second, so rounding 59.996" carries into the minute.
  final total = (value.abs() * 360000).round();
  final deg = total ~/ 360000;
  final min = (total % 360000) ~/ 6000;
  final sec = (total % 6000) / 100;
  final hemi = isLat ? (value < 0 ? 'S' : 'N') : (value < 0 ? 'W' : 'E');
  return "$deg°${min.toString().padLeft(2, '0')}'${sec.toStringAsFixed(2)}\"$hemi";
}
