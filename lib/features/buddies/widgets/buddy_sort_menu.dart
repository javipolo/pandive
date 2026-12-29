/// Menu with the orders of the buddy list. Opens from [child], or from a sort
/// icon without it.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/features/buddies/logic/buddy_sort.dart';
import 'package:pandive/l10n/app_localizations.dart';

String buddySortLabel(AppLocalizations t, BuddySort sort) => switch (sort) {
      BuddySort.name => t.sortByName,
      BuddySort.dives => t.sortByDives,
      BuddySort.recent => t.sortRecent,
    };

class BuddySortMenu extends StatelessWidget {
  final BuddySort value;
  final ValueChanged<BuddySort> onSelected;
  final Widget? child;
  const BuddySortMenu(
      {super.key, required this.value, required this.onSelected, this.child});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return PopupMenuButton<BuddySort>(
      icon: child == null ? const Icon(Icons.sort) : null,
      initialValue: value,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final s in BuddySort.values)
          PopupMenuItem(value: s, child: Text(buddySortLabel(t, s))),
      ],
      child: child,
    );
  }
}
