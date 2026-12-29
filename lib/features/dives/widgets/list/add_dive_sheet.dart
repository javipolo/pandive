/// "Add dive" bottom sheet: manual or transfer from the computer.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/dive_computer/screens/computer_pick_screen.dart';
import 'package:pandive/features/dives/screens/dive_editor_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

enum _Add { transfer, manual }

/// Shows the sheet and navigates to the chosen screen (manual entry or transfer).
/// Returns the id of the newly created dive (manual entry) so it can be highlighted;
/// null if cancelled or it was a transfer.
Future<int?> showAddDiveSheet(
    BuildContext context, DivemateDb db, Settings settings) async {
  final t = AppLocalizations.of(context);
  // Web: no dive computer download, so straight to manual entry.
  final choice = isWeb ? _Add.manual : await showModalBottomSheet<_Add>(
    context: context,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.bluetooth),
          title: Text(t.diveTransfer),
          onTap: () => Navigator.pop(context, _Add.transfer),
        ),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: Text(t.newDiveManual),
          onTap: () => Navigator.pop(context, _Add.manual),
        ),
      ]),
    ),
  );
  if (!context.mounted || choice == null) return null;
  if (choice == _Add.manual) {
    return Navigator.of(context)
        .push<int>(MaterialPageRoute(builder: (_) => DiveEditorScreen(db: db)));
  }
  await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ComputerPickScreen(db: db, settings: settings)));
  return null;
}
