/// Dive list with batch selection and all actions (stats,
/// merge, adjust time, export, trip, dive type, gear, tags, delete). Controlled:
/// the parent passes `dives` and reloads in `onChanged` after each mutation.
/// Used in the main tab and in the filtered lists (by site, buddy or tag).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/widgets/multi_select.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/features/dives/logic/adjust_time.dart';
import 'package:pandive/features/dives/logic/bulk_edit.dart';
import 'package:pandive/features/dives/logic/export/export_selection.dart';
import 'package:pandive/features/dives/logic/gear_edit.dart';
import 'package:pandive/features/dives/screens/dive_detail_screen.dart';
import 'package:pandive/features/dives/widgets/list/dives_selection_bar.dart';
import 'package:pandive/features/dives/widgets/list/month_grouped_dives.dart';
import 'package:pandive/features/stats/screens/selection_stats_screen.dart';
import 'package:pandive/features/trips/logic/assign_trip_action.dart';
import 'package:pandive/l10n/app_localizations.dart';

class DivesActionList extends StatefulWidget {
  final DivemateDb db;
  final Settings settings;
  final List<Dive> dives;
  final Set<int> caveIds;
  final bool collapseAll;
  final int? highlightDiveId; // newly added dive (highlight/scroll to)
  final VoidCallback onChanged; // the parent reloads its list
  final ValueChanged<bool>? onSelectionMode;

  const DivesActionList({
    super.key,
    required this.db,
    required this.settings,
    required this.dives,
    required this.caveIds,
    required this.onChanged,
    this.collapseAll = false,
    this.highlightDiveId,
    this.onSelectionMode,
  });

  @override
  State<DivesActionList> createState() => _DivesActionListState();
}

class _DivesActionListState extends State<DivesActionList>
    with MultiSelect {
  @override
  void onSelectingChanged(bool selecting) =>
      widget.onSelectionMode?.call(selecting);

  // Only those listed: a search may have hidden some of the ticked ones, and
  // nothing should happen to a dive that isn't in sight.
  List<Dive> get _picked =>
      [for (final d in widget.dives) if (selected.contains(d.id)) d];
  List<int> get _pickedIds => [for (final d in _picked) d.id];

  Iterable<int> get _allIds => widget.dives.map((d) => d.id);

  void _showStats() => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SelectionStatsScreen(db: widget.db, dives: _picked)));

  Future<void> _onOpen(Dive dive) async {
    if (selecting) return toggleSelected(dive.id);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DiveDetailScreen(
          db: widget.db,
          dives: widget.dives,
          initialIndex: widget.dives.indexOf(dive)),
    ));
    widget.onChanged();
  }

  Future<void> _deleteSel() async {
    final t = AppLocalizations.of(context);
    final ids = _pickedIds;
    if (!await confirmDialog(context, t.deleteDivesConfirm(ids.length),
            confirmLabel: t.delete) ||
        !mounted) {
      return;
    }
    await reportSaveErrors(context, () async {
      widget.db.inTransaction(() {
        widget.db.deleteDives(ids);
        widget.db.autoRenumber();
      });
      _done();
    });
  }

  /// After changing the ticked dives.
  void _done() {
    clearSelection();
    widget.onChanged();
  }

  Future<void> _mergeSel() async {
    final t = AppLocalizations.of(context);
    final gap = widget.settings.mergeGapMinutes;
    final ids = _pickedIds;
    if (!await confirmDialog(context, t.mergeConfirm(ids.length),
            confirmLabel: t.merge) ||
        !mounted) {
      return;
    }
    String failed(AppLocalizations t, Object e) => e is MergeTooFarException
        ? t.mergeTooFar(e.gapMinutes, gap)
        : t.errorSave('$e');
    await reportErrors(context, failed, () async {
      widget.db.inTransaction(() {
        widget.db.mergeDives(ids, maxGapMin: gap);
        widget.db.autoRenumber();
      });
      _done();
    });
  }

  Future<void> _adjustTimeSel() async {
    if (await adjustDivesTime(context, widget.db, _picked)) _done();
  }

  Future<void> _exportSel() async {
    await exportSelectionDdb(context, widget.db, _picked);
    clearSelection();
  }

  Future<void> _assignTripSel() async {
    if (await runAssignToTrip(context, widget.db, _pickedIds)) _done();
  }

  /// Batch edits (dive type, gear, tags).
  Future<void> _bulk(
      Future<bool> Function(BuildContext, DivemateDb, List<int>) run) async {
    if (await run(context, widget.db, _pickedIds)) _done();
  }

  void _onAction(DivesAction action) => switch (action) {
        DivesAction.stats => _showStats(),
        DivesAction.diveType => _bulk(runBulkDiveType),
        DivesAction.gear => _bulk(runBulkGear),
        DivesAction.addTag => _bulk(runBulkAddTag),
        DivesAction.removeTag => _bulk(runBulkRemoveTag),
        DivesAction.adjustTime => _adjustTimeSel(),
        DivesAction.assignTrip => _assignTripSel(),
        DivesAction.merge => _mergeSel(),
        DivesAction.export => _exportSel(),
        DivesAction.delete => _deleteSel(),
      };

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Column(children: [
      if (selecting)
        DivesSelectionBar(
            count: _picked.length,
            onClose: clearSelection,
            onAction: _onAction,
            onSelectAll: () => toggleAll(_allIds),
            allSelected: allSelected(_allIds)),
      Expanded(
        child: widget.dives.isEmpty
            ? Center(child: Text(t.noResults))
            : MonthGroupedDives(
                dives: widget.dives,
                settings: widget.settings,
                caveIds: widget.caveIds,
                highlightDiveId: widget.highlightDiveId,
                onOpen: _onOpen,
                onLongPress: (d) => startSelecting(d.id),
                onToggleGroup: toggleAll,
                selected: selected,
                selectionMode: selecting,
                collapseAll: widget.collapseAll),
      ),
    ]);
  }
}
