/// Selectable row of a downloaded dive (date, depth, duration,
/// sample count).
library;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/l10n/app_localizations.dart';

class DownloadedDiveTile extends StatelessWidget {
  final DownloadedDive dive;
  final bool selected;
  final ValueChanged<bool> onChanged;

  const DownloadedDiveTile({
    super.key,
    required this.dive,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final fmt = DateFormat(
        'd MMM yyyy, HH:mm', Localizations.localeOf(context).languageCode);
    final d = dive;
    final stats = [
      if (d.maxDepth != null) '${d.maxDepth!.toStringAsFixed(1)} m',
      if (d.divetimeSec != null) '${(d.divetimeSec! / 60).round()} min',
      t.samplesCount(d.samples.length),
    ].join('   ');
    return CheckboxListTile(
      value: selected,
      onChanged: (v) => onChanged(v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(d.datetime != null ? fmt.format(d.datetime!) : t.dive),
      subtitle: Text(stats),
    );
  }
}
