/// Main tabs (IndexedStack). Listens to `dataRevision` to refresh
/// without reopening the DB (soft reload after writes in tools).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/buddies/screens/buddies_tab.dart';
import 'package:pandive/features/dives/screens/dives_tab.dart';
import 'package:pandive/features/equipment/screens/equipment_tab.dart';
import 'package:pandive/features/sites/screens/sites_tab.dart';
import 'package:pandive/features/stats/screens/stats_tab.dart';
import 'package:pandive/features/tags/screens/tags_tab.dart';

class HomeTabs extends StatelessWidget {
  final DivemateDb db;
  final Settings settings;
  final HomeSection section;
  final bool searching;
  final String query;
  final bool collapseAll;
  final bool sortByDives;
  const HomeTabs({
    super.key,
    required this.db,
    required this.settings,
    required this.section,
    required this.searching,
    required this.query,
    required this.collapseAll,
    required this.sortByDives,
  });

  String _q(HomeSection s) => (searching && section == s) ? query : '';

  /// In the order of [HomeSection].
  List<Widget> _tabs(int v) => [
        DivesTab(
            key: ValueKey('dives-$v'),
            db: db,
            settings: settings,
            query: _q(HomeSection.dives),
            collapseAll: collapseAll),
        SitesTab(
            key: ValueKey('sites-$v'),
            db: db,
            settings: settings,
            query: _q(HomeSection.sites),
            collapseAll: collapseAll,
            sortByDives: sortByDives),
        BuddiesTab(
            key: ValueKey('buddies-$v'),
            db: db,
            settings: settings,
            query: _q(HomeSection.buddies)),
        TagsTab(
            key: ValueKey('tags-$v'),
            db: db,
            settings: settings,
            query: _q(HomeSection.tags)),
        EquipmentTab(key: ValueKey('equip-$v'), db: db),
        StatsTab(key: ValueKey('stats-$v'), db: db),
      ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: dataRevision,
      builder: (context, rev, _) {
        return IndexedStack(
          index: section.index,
          children: [
            for (final (i, tab) in _tabs(rev).indexed)
              // Hidden tabs are built too: without this their buttons take part
              // in the animation when a page opens over this one.
              HeroMode(enabled: i == section.index, child: tab),
          ],
        );
      },
    );
  }
}
