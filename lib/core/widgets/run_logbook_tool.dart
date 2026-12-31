/// The common ending of what changes many rows of the logbook at once (tools,
/// batch actions): a "working" notice, the refresh of the tabs and how many rows changed, or the error.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Runs [write], which returns how many rows it changed, and tells it with
/// [result]. [label]: what it says meanwhile. Returns that number, 0 if it
/// failed.
Future<int> runLogbookTool(BuildContext context, int Function() write,
    String Function(AppLocalizations t, int n) result, {String? label}) async {
  var n = 0;
  await reportSaveErrors(context, () async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    n = await withProgress(context, label ?? t.working, () async => write());
    bumpDataRevision();
    messenger.showSnackBar(SnackBar(content: Text(result(t, n))));
  });
  return n;
}
