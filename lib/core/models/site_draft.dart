/// The editable part of a dive site, as the site editor and the site import
/// handle it.
library;

import 'package:pandive/core/models/dive_site.dart';

class SiteDraft {
  final String? name;
  final String? country;
  final String? waterName;
  final String? region;
  final double? lat;
  final double? lon;
  final String? notes;

  const SiteDraft({
    this.name,
    this.country,
    this.waterName,
    this.region,
    this.lat,
    this.lon,
    this.notes,
  });

  SiteDraft.of(DiveSite s)
      : this(
          name: s.name,
          country: s.country,
          waterName: s.waterName,
          region: s.region,
          lat: s.lat,
          lon: s.lon,
          notes: s.notes,
        );

  /// With the given fields replaced; null keeps the current value.
  SiteDraft copyWith({
    String? name,
    String? country,
    String? region,
    double? lat,
    double? lon,
  }) =>
      SiteDraft(
        name: name ?? this.name,
        country: country ?? this.country,
        waterName: waterName,
        region: region ?? this.region,
        lat: lat ?? this.lat,
        lon: lon ?? this.lon,
        notes: notes,
      );
}
