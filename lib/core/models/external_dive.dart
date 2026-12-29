/// A dive read from another program's file (Subsurface, UDDF, SSI), before it
/// goes into the logbook: everything by name, nothing from the database.
library;

import 'package:pandive/core/models/cylinder.dart';
import 'package:pandive/core/models/downloaded_dive.dart';

class ExternalDive {
  final DateTime when;
  final String? place;
  final String? country;
  final double? lat;
  final double? lon;
  final String? comments;
  final List<String> buddies;
  final List<String> tags;
  final double? maxDepth;
  final double? avgDepth;
  final double? durationMin;
  final double? waterTemp;
  final double? airTemp;
  final String? computer;

  /// The file's own value ("H:MM"), if it has one.
  final String? surfaceInterval;
  final List<Cylinder> cylinders;
  final List<DiveSample> samples;

  const ExternalDive({
    required this.when,
    this.place,
    this.country,
    this.lat,
    this.lon,
    this.comments,
    this.buddies = const [],
    this.tags = const [],
    this.maxDepth,
    this.avgDepth,
    this.durationMin,
    this.waterTemp,
    this.airTemp,
    this.computer,
    this.surfaceInterval,
    this.cylinders = const [],
    this.samples = const [],
  });
}
