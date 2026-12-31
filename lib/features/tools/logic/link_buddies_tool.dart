/// Tool: links buddies of old dives (`Buddy` text without
/// `BuddyIDs`) so they count in Pandive. Asks for confirmation and reports how many
/// dives were updated.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/features/tools/logic/run_logbook_tool.dart';
import 'package:pandive/l10n/app_localizations.dart';

Future<void> runLinkBuddies(BuildContext context, DivemateDb db) async {
  final t = AppLocalizations.of(context);
  if (!await confirmDialog(context, t.linkBuddiesConfirm,
          confirmLabel: t.linkBuddies) ||
      !context.mounted) {
    return;
  }
  await runLogbookTool(
      context, db.backfillBuddyIds, (t, n) => t.linkBuddiesResult(n));
}
