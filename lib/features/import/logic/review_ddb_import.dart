/// Imports dives from another .ddb: the list to choose from, the import with
/// its progress and the summary of what came in.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/core/widgets/dialogs/import_progress.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/features/import/logic/import_dives.dart';
import 'package:pandive/features/import/screens/import_dives_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// [from] is opened read-only and must stay open until this ends.
Future<void> reviewDdbImport(BuildContext context,
    {required DivemateDb from, required DivemateDb to}) async {
  final nav = Navigator.of(context);
  final rows = await withProgress(
      context, AppLocalizations.of(context).readingDdb,
      () async => planDdbImport(from: from, to: to));
  await nav.push(MaterialPageRoute<void>(
      builder: (_) => ImportDivesScreen(
          rows: rows,
          onImport: (context, keys) async {
            final r = await withProgressBar(
                context,
                AppLocalizations.of(context).importing,
                (p) => importDivesFromDb(
                    from: from, to: to, only: keys, onProgress: p));
            if (context.mounted) await _showSummary(context, r);
            showImportedDives(nav);
          })));
}

Future<void> _showSummary(BuildContext context, DdbImportResult r) {
  final t = AppLocalizations.of(context);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.importSummaryTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.importSummaryImported(r.imported)),
          Text(t.importSummaryDuplicates(r.duplicates)),
          Text(t.importSummaryNotSelected(r.notSelected)),
          Text(t.importSummaryNewSites(r.newSites)),
          Text(t.importSummaryNewBuddies(r.newBuddies)),
        ],
      ),
      actions: [
        FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(MaterialLocalizations.of(ctx).okButtonLabel)),
      ],
    ),
  );
}
