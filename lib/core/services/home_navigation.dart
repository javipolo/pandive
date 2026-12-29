/// Navigation requests to the main screen from screens stacked
/// on top (e.g. after importing: go back to the dives list).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/data_revision.dart';

/// Requested section (bottom bar index); consumed by HomeScreen.
final ValueNotifier<int?> homeSectionRequest = ValueNotifier<int?>(null);

/// Asks to show the dives list (section 0).
void requestDivesList() => homeSectionRequest.value = 0;

/// The end of every import: back to the main screen, on the dives list with the
/// new dives in it.
void showImportedDives(NavigatorState nav) {
  bumpDataRevision();
  requestDivesList();
  nav.popUntil((r) => r.isFirst);
}
