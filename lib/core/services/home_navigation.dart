/// Navigation requests to the main screen from screens stacked
/// on top (e.g. after importing: go back to the dives list).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/data_revision.dart';

/// The sections of the main screen, in the order of its tabs. The first ones
/// are in the bottom bar and the rest in the side menu.
enum HomeSection {
  dives,
  sites,
  buddies,
  tags,
  equipment,
  stats;

  bool get inBottomBar => index <= buddies.index;
}

/// Requested section; consumed by HomeScreen.
final ValueNotifier<HomeSection?> homeSectionRequest = ValueNotifier(null);

/// Asks to show the dives list.
void requestDivesList() => homeSectionRequest.value = HomeSection.dives;

/// The end of every import: back to the main screen, on the dives list with the
/// new dives in it.
void showImportedDives(NavigatorState nav) {
  bumpDataRevision();
  requestDivesList();
  nav.popUntil((r) => r.isFirst);
}
