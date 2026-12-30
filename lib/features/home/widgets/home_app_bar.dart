/// Main screen AppBar: title or search box, and actions (search,
/// collapse groups, sort by dive count) with the sync status in front.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/home/widgets/search_results_bar.dart';
import 'package:pandive/features/sync/widgets/sync_indicator.dart';
import 'package:pandive/l10n/app_localizations.dart';

class HomeAppBar extends StatelessWidget implements PreferredSizeWidget {
  final DivemateDb db;
  final HomeSection section;
  final String title;
  final bool searching;
  final String query;
  final TextEditingController searchCtrl;
  final bool collapseAll;
  final bool sortByDives;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onStartSearch;
  final VoidCallback onExitSearch;
  final VoidCallback onToggleCollapse;
  final VoidCallback onToggleSort;
  final VoidCallback onMap;
  const HomeAppBar({
    super.key,
    required this.db,
    required this.section,
    required this.title,
    required this.searching,
    required this.query,
    required this.searchCtrl,
    required this.collapseAll,
    required this.sortByDives,
    required this.onQueryChanged,
    required this.onStartSearch,
    required this.onExitSearch,
    required this.onToggleCollapse,
    required this.onToggleSort,
    required this.onMap,
  });

  bool get _inSites => section == HomeSection.sites;
  bool get _canSearch =>
      section != HomeSection.equipment && section != HomeSection.stats;
  // Sites sorted by dives have no country groups to collapse.
  bool get _canCollapse =>
      section == HomeSection.dives || (_inSites && !sortByDives);

  @override
  Size get preferredSize => Size.fromHeight(
      kToolbarHeight + (searching && query.trim().isNotEmpty ? 48 : 0));

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AppBar(
      bottom: (searching && query.trim().isNotEmpty)
          ? SearchResultsBar(db: db, section: section, query: query)
          : null,
      leading: searching
          ? IconButton(
              icon: const Icon(Icons.arrow_back), onPressed: onExitSearch)
          : null,
      title: searching
          ? TextField(
              controller: searchCtrl,
              autofocus: true,
              decoration:
                  InputDecoration(hintText: t.search, border: InputBorder.none),
              onChanged: onQueryChanged,
            )
          : Text(title),
      actions: searching
          ? [IconButton(icon: const Icon(Icons.clear), onPressed: onExitSearch)]
          : [
              const SyncIndicator(),
              if (_canSearch)
                IconButton(
                    tooltip: t.search,
                    icon: const Icon(Icons.search),
                    onPressed: onStartSearch),
              if (_inSites)
                IconButton(
                    tooltip: t.mapTitle,
                    icon: const Icon(Icons.map_outlined),
                    onPressed: onMap),
              if (_inSites)
                IconButton(
                    tooltip: t.sortByDives,
                    icon: Icon(sortByDives
                        ? Icons.sort_by_alpha
                        : Icons.format_list_numbered),
                    onPressed: onToggleSort),
              if (_canCollapse)
                IconButton(
                    iconSize: 30,
                    icon: Icon(
                        collapseAll ? Icons.unfold_more : Icons.unfold_less),
                    onPressed: onToggleCollapse)
              // In sites, sorting by dives removes collapse: leave the
              // gap so the other icons don't move.
              else if (_inSites)
                const SizedBox(width: 48),
            ],
    );
  }
}
