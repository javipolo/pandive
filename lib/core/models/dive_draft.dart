/// The editable part of a dive, as the dive editor handles it.
library;

import 'package:pandive/core/models/buddy.dart';
import 'package:pandive/core/models/cylinder.dart';
import 'package:pandive/core/models/dive_gear.dart';
import 'package:pandive/core/models/dive_site.dart';
import 'package:pandive/core/models/port.dart';
import 'package:pandive/core/models/tag.dart';

/// Immutable: saving an edit compares the draft from before with the one from
/// after and writes only what differs.
class DiveDraft {
  final DateTime when;
  final double? maxDepth;
  final double? avgDepth;
  final double? durationMin;
  final double? waterTemp;
  final double? airTemp;
  final DiveGear gear;
  final bool gearRepeated; // as an earlier dive had it, not entered
  final String? surfaceInterval;
  final String? comments;
  final int rating;
  final String? diveType;
  final DiveSite? site;
  final Port? port;
  final List<Buddy> buddies;
  final List<Tag> tags;
  final List<Cylinder> tanks;

  const DiveDraft({
    required this.when,
    this.maxDepth,
    this.avgDepth,
    this.durationMin,
    this.waterTemp,
    this.airTemp,
    this.gear = const DiveGear(),
    this.gearRepeated = false,
    this.surfaceInterval,
    this.comments,
    this.rating = 0,
    this.diveType,
    this.site,
    this.port,
    this.buddies = const [],
    this.tags = const [],
    this.tanks = const [],
  });
}
