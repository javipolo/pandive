/// Periods offered to thin the exported profile samples: steps that are a
/// whole number of the recorded interval, so every row is a real sample.
library;

import 'package:pandive/l10n/app_localizations.dart';

const _wanted = [10, 15, 20, 30, 60, 120, 300, 600]; // seconds

/// Steps (in samples) for a profile recorded every [interval] seconds,
/// beyond the original (step 1). The nearest multiple of [interval] to each
/// wanted period, without repeats.
List<int> samplePeriodSteps(int interval) {
  if (interval <= 0) return const [];
  final steps = <int>[];
  for (final p in _wanted) {
    final step = (p / interval).round();
    if (step > 1 && !steps.contains(step)) steps.add(step);
  }
  return steps;
}

/// "Every 30 s", "Every 2 min".
String samplePeriodLabel(int seconds, AppLocalizations t) =>
    seconds >= 60 && seconds % 60 == 0
        ? t.everyMinutes(seconds ~/ 60)
        : t.everySeconds(seconds);

/// Rows of a table of [samples] thinned to one of every [step] (the last
/// sample is always kept).
int thinnedCount(int samples, int step) {
  if (samples <= 0 || step <= 1) return samples;
  final last = samples - 1;
  return last ~/ step + 1 + (last % step == 0 ? 0 : 1);
}
