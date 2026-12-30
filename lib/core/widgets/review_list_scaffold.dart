/// Screen to review a list before applying something to it: a header, the rows
/// to tick, "select all" in the bar and the action with how many are ticked.
/// Whoever uses it keeps the selection and applies it.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

class ReviewListScaffold extends StatelessWidget {
  final String title;
  final String? header;
  final int unreadable; // what the file had and can't be listed: said if any
  final Widget? option; // e.g. a switch that changes what will be done
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool allSelected;
  final VoidCallback? onToggleAll; // null = no "select all"
  final String actionLabel;
  final IconData actionIcon;
  final int selectedCount;
  final VoidCallback onApply;

  const ReviewListScaffold({
    super.key,
    required this.title,
    this.header,
    this.unreadable = 0,
    this.option,
    required this.itemCount,
    required this.itemBuilder,
    this.allSelected = false,
    this.onToggleAll,
    required this.actionLabel,
    this.actionIcon = Icons.download,
    required this.selectedCount,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: [
        if (onToggleAll != null)
          IconButton(
            tooltip: allSelected ? t.deselectAll : t.selectAll,
            icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
            onPressed: onToggleAll,
          ),
      ]),
      body: Column(children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(header!, style: Theme.of(context).textTheme.bodyMedium),
          ),
        if (unreadable > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Text(t.importUnreadable(unreadable),
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ?option,
        Expanded(
          child: itemCount == 0
              ? Center(child: Text(t.nothingToImport))
              : ListView.builder(
                  itemCount: itemCount, itemBuilder: itemBuilder),
        ),
      ]),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(
            12, 8, 12, 16 + MediaQuery.paddingOf(context).bottom),
        child: FilledButton.icon(
          onPressed: selectedCount == 0 ? null : onApply,
          icon: Icon(actionIcon),
          label: Text('$actionLabel ($selectedCount)'),
        ),
      ),
    );
  }
}
