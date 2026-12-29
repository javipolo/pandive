/// Gas consumption at the surface: RMV in l/min and SAC in bar/min.
///
/// RMV = Σ(ΔP_bar · litres) / (time_min · (avg_depth_m / 10 + 1)); the SAC is
/// the same without the litres, so it depends on the cylinder.
library;

import 'package:pandive/core/models/models.dart';

/// Litres per minute, adding up the gas used from all the cylinders with size
/// and pressures. Null if something is missing.
double? computeRmv(
  List<Cylinder> tanks, {
  required double? divetimeMin,
  required double? avgDepthM,
}) =>
    _atSurface(
        [for (final t in tanks) if (t.size != null) _drop(t) * t.size!],
        divetimeMin,
        avgDepthM);

/// Bar per minute, adding up the pressure drops.
double? computeSac(
  List<Cylinder> tanks, {
  required double? divetimeMin,
  required double? avgDepthM,
}) =>
    _atSurface([for (final t in tanks) _drop(t)], divetimeMin, avgDepthM);

/// Bar used from [t]; 0 if unknown.
double _drop(Cylinder t) {
  final start = t.pressureStart, end = t.pressureEnd;
  return start == null || end == null || end > start ? 0 : start - end;
}

/// The total of [used] per minute, at 1 bar instead of at the average depth.
double? _atSurface(List<double> used, double? minutes, double? avgDepthM) {
  if (minutes == null || minutes <= 0) return null;
  if (avgDepthM == null || avgDepthM <= 0) return null;
  final total = used.fold(0.0, (a, b) => a + b);
  return total <= 0 ? null : total / (minutes * (avgDepthM / 10 + 1));
}
