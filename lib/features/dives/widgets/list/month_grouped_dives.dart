/// Dive list grouped by year and, within, by month. Collapsible,
/// batch-selectable headers (whole year or month). "Collapse all"
/// (top bar) collapses the years.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/widgets/scroll_helpers.dart';
import 'package:intl/intl.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/dives/logic/dive_groups.dart';
import 'package:pandive/features/dives/widgets/list/dive_group_header.dart';
import 'package:pandive/features/dives/widgets/list/dive_row.dart';

class MonthGroupedDives extends StatefulWidget {
  final List<Dive> dives;
  final Settings settings;
  final Set<int> caveIds;
  final ValueChanged<Dive> onOpen;
  final ValueChanged<Dive>? onLongPress;
  final void Function(List<int> ids)? onToggleGroup;
  final Set<int> selected; // dive ids
  final bool selectionMode;
  final bool collapseAll;
  final int? highlightDiveId; // newly added dive (highlight + scroll to)
  const MonthGroupedDives({
    super.key,
    required this.dives,
    required this.settings,
    this.caveIds = const {},
    required this.onOpen,
    this.onLongPress,
    this.onToggleGroup,
    this.selected = const {},
    this.selectionMode = false,
    this.collapseAll = false,
    this.highlightDiveId,
  });

  @override
  State<MonthGroupedDives> createState() => _MonthGroupedDivesState();
}

class _MonthGroupedDivesState extends State<MonthGroupedDives> {
  final Set<GroupKey> _collapsed = {};
  final _hlKey = GlobalKey();

  @override
  void didUpdateWidget(MonthGroupedDives old) {
    super.didUpdateWidget(old);
    _onCollapseChange(old);
    if (widget.highlightDiveId != null &&
        widget.highlightDiveId != old.highlightDiveId) {
      scrollToHighlight(_hlKey);
    }
  }

  void _onCollapseChange(MonthGroupedDives old) {
    if (old.collapseAll == widget.collapseAll) return;
    _collapsed.clear();
    if (!widget.collapseAll) return;
    for (final y in groupByYearMonth(widget.dives)) {
      _collapsed
        ..add(y.key)
        ..addAll(y.months.map((m) => m.key));
    }
  }

  void _toggle(GroupKey k) =>
      setState(() => _collapsed.contains(k) ? _collapsed.remove(k) : _collapsed.add(k));

  // Collapsing a year also collapses its months; expanding it only shows the year.
  void _toggleYear(YearGroup y) => setState(() {
        if (!_collapsed.remove(y.key)) {
          _collapsed
            ..add(y.key)
            ..addAll(y.months.map((m) => m.key));
        }
      });

  bool get _groupSel => widget.selectionMode && widget.onToggleGroup != null;

  @override
  Widget build(BuildContext context) {
    final monthFmt =
        DateFormat('MMMM', Localizations.localeOf(context).languageCode);
    final rows = <Widget>[];
    for (final y in groupByYearMonth(widget.dives)) {
      final yCollapsed = _collapsed.contains(y.key);
      rows.add(_header('${y.key.year ?? '—'}', y.indices, yCollapsed, true,
          () => _toggleYear(y)));
      if (yCollapsed) continue;
      for (final m in y.months) {
        final mCollapsed = _collapsed.contains(m.key);
        final date = widget.dives[m.indices.first].date;
        rows.add(_header(date == null ? '—' : monthFmt.format(date), m.indices,
            mCollapsed, false, () => _toggle(m.key)));
        if (mCollapsed) continue;
        for (final i in m.indices) {
          final dive = widget.dives[i];
          final row = DiveRow(
            dive: dive,
            settings: widget.settings,
            isCave: widget.caveIds.contains(dive.id),
            selected: widget.selected.contains(dive.id),
            onTap: () => widget.onOpen(dive),
            onLongPress: widget.onLongPress == null
                ? null
                : () => widget.onLongPress!(dive),
          );
          rows.add(dive.id == widget.highlightDiveId
              ? Material(
                  key: _hlKey,
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: 0.6),
                  child: row)
              : row);
        }
      }
    }
    return ListView(children: rows);
  }

  Widget _header(String label, List<int> indices, bool collapsed, bool isYear,
      VoidCallback onCollapse) {
    final ids = [for (final i in indices) widget.dives[i].id];
    final allSel = ids.every(widget.selected.contains);
    return DiveGroupHeader(
      label: label,
      count: ids.length,
      collapsed: collapsed,
      isYear: isYear,
      selectedGroup: _groupSel && allSel,
      onTap: _groupSel ? () => widget.onToggleGroup!(ids) : onCollapse,
      onLongPress:
          widget.onToggleGroup == null ? null : () => widget.onToggleGroup!(ids),
    );
  }
}
