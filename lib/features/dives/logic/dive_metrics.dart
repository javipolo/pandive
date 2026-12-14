/// Computed figures of a dive (average temperature, gas consumption, partial
/// pressures) on top of its [DiveFacts]. Used by the dive detail and the PDF.
library;

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/sac.dart';
import 'package:pandive/features/dives/logic/dive_facts.dart';

class DiveMetrics {
  final DiveFacts facts;
  final double? avgTemp; // °C
  final double? sacBar; // bar/min
  final double? rmv; // l/min
  final double? maxPpO2; // bar, main mix at max depth
  final double? maxPpHe; // bar, null without helium

  const DiveMetrics({
    required this.facts,
    this.avgTemp,
    this.sacBar,
    this.rmv,
    this.maxPpO2,
    this.maxPpHe,
  });

  factory DiveMetrics.of(
      DivemateDb db, Dive dive, DiveProfile? profile, List<Cylinder> cyls) {
    final facts = DiveFacts.of(dive, profile);
    final temps =
        profile?.temps.whereType<double>().toList() ?? const <double>[];
    final main = cyls.isEmpty ? null : cyls.first;
    final fO2 = (main?.o2 ?? dive.o2 ?? 21) / 100;
    final fHe = (main?.he ?? 0) / 100;
    final ata = dive.maxDepth == null ? null : dive.maxDepth! / 10 + 1;
    return DiveMetrics(
      facts: facts,
      avgTemp: db.diveAvgTemp(dive.id) ??
          (temps.isEmpty
              ? null
              : temps.reduce((a, b) => a + b) / temps.length),
      sacBar: computeSacBar(cyls,
          divetimeMin: dive.durationMin, avgDepthM: facts.avgDepth),
      rmv: computeSac(cyls,
          divetimeMin: dive.durationMin, avgDepthM: facts.avgDepth),
      maxPpO2: ata == null ? null : fO2 * ata,
      maxPpHe: ata == null || fHe <= 0 ? null : fHe * ata,
    );
  }
}
