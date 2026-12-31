/// Weight, suit and undersuit of several dives: the batch action, and the
/// review of what a download repeated from earlier dives.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/run_logbook_tool.dart';
import 'package:pandive/features/dives/widgets/editor/gear_dialog.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Asks for the gear of [diveIds] and writes what was changed. Returns whether
/// anything was.
Future<bool> runBulkGear(
    BuildContext context, DivemateDb db, List<int> diveIds) async {
  if (diveIds.isEmpty) return false;
  final edit = await showGearDialog(
      context, [for (final id in diveIds) ?db.getDive(id)?.gear],
      suits: db.usedSuits(), undersuits: db.usedUndersuits());
  if (edit == null || edit.before == edit.after || !context.mounted) {
    return false;
  }
  return await runLogbookTool(
          context,
          () => db.setDivesGear(diveIds, edit.before, edit.after),
          (t, n) => t.gearSet(n),
          label: AppLocalizations.of(context).saving) >
      0;
}

/// "6 kg · Drysuit · Thick".
String gearText(DiveGear g) => [
      if (g.weight case final w?)
        '${w.toStringAsFixed(w == w.roundToDouble() ? 0 : 1)} kg',
      ?g.suit,
      ?g.undersuit,
    ].join(' · ');

/// Shows the gear that the just saved [diveIds] repeat from earlier dives, with
/// the chance to change it in all of them. Nothing if none was repeated.
Future<void> reviewRepeatedGear(
    BuildContext context, DivemateDb db, List<int> diveIds) async {
  final repeated = <int>[];
  final counts = <DiveGear, int>{};
  for (final id in diveIds) {
    final d = db.getDive(id);
    if (d == null || !d.gearRepeated) continue;
    repeated.add(id);
    counts.update(d.gear, (n) => n + 1, ifAbsent: () => 1);
  }
  if (repeated.isEmpty) return;
  final t = AppLocalizations.of(context);
  final change = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.gearRepeatedTitle),
      content: Text([
        for (final e in counts.entries) t.gearRepeatedOn(gearText(e.key), e.value),
      ].join('\n')),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.gearChange)),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.gearKeep)),
      ],
    ),
  );
  if (change == true && context.mounted) {
    await runBulkGear(context, db, repeated);
  }
}
