/// Bottom navigation bar of the main screen (dives, sites, buddies).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

class HomeNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  const HomeNavBar(
      {super.key, required this.selectedIndex, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    // Tags/Equipment/Stats (index > 2) live in the side menu: there no tab
    // is highlighted. NavigationBar always needs a selected index, so it gets
    // 0 drawn exactly like the others (no indicator, unselected style).
    final none = selectedIndex > 2;
    final cs = Theme.of(context).colorScheme;
    final plain = Theme.of(context)
        .textTheme
        .labelMedium
        ?.copyWith(color: cs.onSurfaceVariant);
    return NavigationBar(
      selectedIndex: none ? 0 : selectedIndex,
      onDestinationSelected: onSelected,
      indicatorColor: none ? Colors.transparent : null,
      labelTextStyle: none ? WidgetStatePropertyAll(plain) : null,
      destinations: [
        _dest(Icons.scuba_diving_outlined, Icons.scuba_diving, t.navDives,
            none, cs),
        _dest(Icons.place_outlined, Icons.place, t.navSites, none, cs),
        _dest(Icons.people_outline, Icons.people, t.buddies, none, cs),
      ],
    );
  }

  NavigationDestination _dest(IconData icon, IconData selected, String label,
          bool none, ColorScheme cs) =>
      NavigationDestination(
          icon: Icon(icon),
          selectedIcon: none
              ? Icon(icon, color: cs.onSurfaceVariant)
              : Icon(selected),
          label: label);
}
