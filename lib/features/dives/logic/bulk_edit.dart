/// Batch actions over the selected dives: set/clear the dive type and
/// add/remove a tag. Each one asks what to apply, writes in one transaction
/// and reports with a snackbar. They return true if anything changed.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/widgets/dialogs/name_dialog.dart';
import 'package:pandive/features/dives/logic/apply_dive_type.dart';
import 'package:pandive/core/widgets/dialogs/choice_sheet.dart';
import 'package:pandive/core/widgets/run_logbook_tool.dart';
import 'package:pandive/features/dive_types/widgets/dive_type_picker_field.dart';
import 'package:pandive/l10n/app_localizations.dart';

Future<bool> _write(BuildContext context, DivemateDb db, int Function() write,
        String Function(AppLocalizations t, int n) result) async =>
    await runLogbookTool(context, () => db.inTransaction(write), result,
        label: AppLocalizations.of(context).saving) >
    0;

/// Sets a dive type on all [diveIds] (adding its cylinders as the editor
/// does: empty cylinders are replaced, filled ones of the same kind kept) or
/// clears it (cylinders untouched).
Future<bool> runBulkDiveType(
    BuildContext context, DivemateDb db, List<int> diveIds) async {
  if (diveIds.isEmpty) return false;
  final t = AppLocalizations.of(context);
  final types = db.listDiveTypes();
  final pick = await showChoiceSheet<({DiveType? type})>(
      context,
      [
        Choice(Icons.block, t.bulkNoDiveType, (type: null)),
        for (final d in types) diveTypeChoice(d, (type: d)),
      ],
      title: t.bulkDiveType);
  if (pick == null || !context.mounted) return false;
  final type = pick.type;
  if (type != null &&
      type.tanks.isNotEmpty &&
      !await confirmDialog(
          context, t.bulkDiveTypeTanksConfirm(type.name, diveIds.length),
          confirmLabel: t.apply)) {
    return false;
  }
  if (!context.mounted) return false;
  return _write(context, db, () {
    var n = db.setDivesType(type?.name, diveIds);
    if (type != null && type.tanks.isNotEmpty) {
      for (final id in diveIds) {
        if (_applyTanks(db, id, type.tanks)) n++;
      }
    }
    return n;
  },
      (t, _) => type == null
          ? t.bulkDiveTypeCleared(diveIds.length)
          : t.bulkDiveTypeSet(type.name, diveIds.length));
}

/// Applies the type's cylinder template to one dive; true if it changed.
bool _applyTanks(DivemateDb db, int diveId, List<Cylinder> template) {
  final cur = db.diveTanks(diveId);
  final kept = cur.where(tankHasPressure).length;
  final next = applyDiveTypeTanks(cur, template,
      computerO2: db.getDive(diveId)?.o2);
  if (kept == cur.length && next.length == kept) return false;
  db.setDiveTanks(diveId, next);
  return true;
}

/// Adds a tag (existing or new) to all [diveIds].
Future<bool> runBulkAddTag(
    BuildContext context, DivemateDb db, List<int> diveIds) async {
  if (diveIds.isEmpty) return false;
  final t = AppLocalizations.of(context);
  final tags = db.listTags();
  final pick = await showChoiceSheet<({Tag? tag})>(
      context,
      [
        Choice(Icons.add, t.newTag, (tag: null)),
        for (final tag in tags)
          Choice(Icons.label_outline, tag.name, (tag: tag)),
      ],
      title: t.bulkAddTag);
  if (pick == null || !context.mounted) return false;
  final name = pick.tag?.name ?? (await nameDialog(context, t.newTag))?.trim();
  if (name == null || name.isEmpty || !context.mounted) return false;
  return _write(
      context,
      db,
      () => db.addTagToDives(
          pick.tag?.id ?? db.findOrCreateTag(name), diveIds),
      (t, n) => t.bulkTagAdded(name, n));
}

/// Removes one of the selection's own tags from all [diveIds]. Tags
/// inherited from the site or dive type can't be removed per dive: the
/// snackbar says how many keep it that way.
Future<bool> runBulkRemoveTag(
    BuildContext context, DivemateDb db, List<int> diveIds) async {
  if (diveIds.isEmpty) return false;
  final t = AppLocalizations.of(context);
  final counts = db.ownTagCounts(diveIds);
  final pick = await showChoiceSheet<int>(
    context,
    [
      for (final (tag, count) in counts)
        Choice(Icons.label_off_outlined, tag.name, tag.id,
            subtitle: t.bulkTagOnDives(count)),
    ],
    title: t.bulkRemoveTag,
    emptyText: t.bulkNoOwnTags,
  );
  if (pick == null || !context.mounted) return false;
  final name = counts.firstWhere((c) => c.$1.id == pick).$1.name;
  return _write(context, db, () => db.removeTagFromDives(pick, diveIds),
      (t, n) {
    final still = db.diveIdsWithTag(name).intersection(diveIds.toSet()).length;
    final msg = t.bulkTagRemoved(name, n);
    return still == 0 ? msg : '$msg. ${t.bulkTagStillInherited(still)}';
  });
}
