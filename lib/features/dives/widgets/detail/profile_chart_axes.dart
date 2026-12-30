/// Axes and tooltip of the profile chart (ProfileChart helper functions).
library;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/models/models.dart';

double niceStep(double range, int target) {
  if (range <= 0) return 1;
  final raw = range / target;
  for (final s in [1, 2, 5, 10, 15, 20, 30, 50, 100]) {
    if (s >= raw) return s.toDouble();
  }
  return 100;
}

/// Temperature axis limits: at least 5 °C, with some air above and below.
(double, double) tempRange(Iterable<double> temps) {
  var lo = temps.reduce((a, b) => a < b ? a : b).floorToDouble();
  var hi = temps.reduce((a, b) => a > b ? a : b).ceilToDouble();
  if (hi - lo < 5) {
    lo = ((hi + lo) / 2 - 2.5).floorToDouble();
    hi = lo + 5;
  }
  final pad = ((hi - lo) / 5).ceil().toDouble();
  return (lo - pad, hi + pad);
}

/// Whether the label at [v] would run into its neighbour: fl_chart also labels
/// the end of the axis, which may fall right next to the last multiple of
/// [step] (120 and 123 min).
bool crowdedLabel(double v, double step) {
  final gap = v.abs() % step;
  final onStep = gap < step * 0.001 || step - gap < step * 0.001;
  return !onStep && gap < step / 2;
}

// Labels with a unit suffix (no axis title): "-5m", "15°C", "15min".
AxisTitles depthAxis(BuildContext c, double step) => AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        interval: step,
        reservedSize: 44,
        getTitlesWidget: (v, m) =>
            Text('${v.round()}m', style: Theme.of(c).textTheme.bodySmall),
      ),
    );

AxisTitles tempAxis(double minY, double tLo, double tHi) {
  final span = tHi - tLo;
  final tempStep = (span / 5).ceil().clamp(1, 1000);
  final step = (-minY) * tempStep / span;
  return AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      interval: step,
      reservedSize: 44,
      getTitlesWidget: (v, m) => crowdedLabel(v, step)
          ? const SizedBox.shrink()
          : Text(
              '${(tLo + (v - minY) / (-minY) * span).round()}°C',
              style: const TextStyle(color: Colors.red, fontSize: 11),
            ),
    ),
  );
}

AxisTitles timeAxis(BuildContext c, double maxTime) {
  final step = niceStep(maxTime, 6);
  return AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      interval: step,
      reservedSize: 28,
      getTitlesWidget: (v, m) => crowdedLabel(v, step)
          ? const SizedBox.shrink()
          : Text('${v.round()}min', style: Theme.of(c).textTheme.bodySmall),
    ),
  );
}

/// [depthSums]: sum of the depths up to each sample, for the average so far.
LineTouchTooltipData profileTooltip(DiveProfile p, List<double> depthSums) {
  return LineTouchTooltipData(
    fitInsideVertically: true,
    fitInsideHorizontally: true,
    getTooltipColor: (_) => Colors.black.withValues(alpha: 0.55),
    getTooltipItems: (spots) => [
      for (final s in spots)
        if (s.barIndex == 0)
          LineTooltipItem(_tip(s.spotIndex, p, depthSums),
              const TextStyle(color: Colors.white, fontSize: 12))
        else
          null,
    ],
  );
}

String _tip(int i, DiveProfile p, List<double> depthSums) {
  final avg = depthSums[i] / (i + 1);
  final ndl = p.ndl[i];
  return [
    '${p.timesMinutes[i].round()} min',
    '${p.depths[i].toStringAsFixed(1)} m',
    if (p.temps[i] case final v?) '${v.toStringAsFixed(1)} °C',
    '∅ ${avg.toStringAsFixed(1)} m',
    if (p.ceiling[i] > 0) ...[
      'TTS ${p.tts[i] ?? '?'} min',
      '⬆ ${p.ceiling[i].round()} m',
    ] else if (ndl != null)
      'NDL ${ndl >= 99 ? '99+' : ndl} min',
    if (p.ppo2[i] case final v?) 'ppO₂ ${v.toStringAsFixed(2)}',
    if (p.cns[i] case final v?) 'CNS ${v.toStringAsFixed(0)} %',
    if (p.pressure[i] case final v?) '${v.toStringAsFixed(0)} bar',
    if (p.rbt[i] case final v?) 'RBT $v min',
  ].join('\n');
}
