/// Dive selection bar: select all and stats as icons, everything else in an
/// overflow menu (dive type, gear, tags, time, trip, merge, export, delete).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/platform.dart';
import 'package:pandive/core/widgets/selection_bar.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// What can be done with the ticked dives.
enum DivesAction {
  stats,
  diveType,
  gear,
  addTag,
  removeTag,
  adjustTime,
  assignTrip,
  merge,
  export,
  delete,
}

class DivesSelectionBar extends StatelessWidget {
  final int count;
  final VoidCallback onClose;
  final ValueChanged<DivesAction> onAction;
  final VoidCallback onSelectAll;
  final bool allSelected;

  const DivesSelectionBar({
    super.key,
    required this.count,
    required this.onClose,
    required this.onAction,
    required this.onSelectAll,
    required this.allSelected,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    PopupMenuItem<DivesAction> item(DivesAction v, IconData icon, String label,
            {bool enabled = true}) =>
        PopupMenuItem(
          value: v,
          enabled: enabled,
          child: ListTile(
              enabled: enabled,
              leading: Icon(icon),
              title: Text(label),
              contentPadding: EdgeInsets.zero),
        );
    return SelectionBar(count: count, onClose: onClose, actions: [
      IconButton(
          tooltip: allSelected ? t.deselectAll : t.selectAll,
          icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
          onPressed: onSelectAll),
      IconButton(
          tooltip: t.navStats,
          icon: const Icon(Icons.bar_chart),
          onPressed: () => onAction(DivesAction.stats)),
      PopupMenuButton<DivesAction>(
        enabled: count > 0,
        onSelected: onAction,
        itemBuilder: (_) => [
          item(DivesAction.diveType, Icons.scuba_diving, t.bulkDiveType),
          item(DivesAction.gear, Icons.fitness_center, t.gearEdit),
          item(DivesAction.addTag, Icons.label_outline, t.bulkAddTag),
          item(DivesAction.removeTag, Icons.label_off_outlined, t.bulkRemoveTag),
          item(DivesAction.adjustTime, Icons.schedule, t.adjustTime),
          item(DivesAction.assignTrip, Icons.luggage, t.assignToTrip),
          item(DivesAction.merge, Icons.merge, t.merge, enabled: count >= 2),
          if (!isWeb) // no files there
            item(DivesAction.export, Icons.share, t.exportSelection),
          const PopupMenuDivider(),
          item(DivesAction.delete, Icons.delete_outline, t.delete),
        ],
      ),
    ]);
  }
}
