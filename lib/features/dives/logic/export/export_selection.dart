/// Exports a .ddb with only the selected dives: full data (depths, duration,
/// temperatures, notes, buddies, computer, cylinders, tags, site with
/// coordinates) and, optionally, the profile. Works both for a buddy to
/// import them as their own ("Import dives") and for "Fill from a buddy's
/// logbook" (which only looks at date/time and site).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/export/ddb_export.dart';
import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/features/dives/widgets/list/export_selection_dialog.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Asks for a name (and whether to include profiles), creates a temp .ddb
/// with [dives] and shares it. The file is named `name - PanDive.ddb`.
Future<void> exportSelectionDdb(
    BuildContext context, DivemateDb source, List<Dive> dives) async {
  final opts = await showExportSelectionDialog(context);
  if (opts == null || !context.mounted) return;
  final f = await withProgress(
      context,
      AppLocalizations.of(context).exporting,
      () => buildTempDdb(
          selectionFileBase(opts.name),
          (out) => copyDives(
              from: source,
              to: out,
              dives: dives,
              withProfiles: opts.profiles)));
  await shareOrSaveFile(f);
}

/// "Name - PanDive", or just "PanDive" without a usable name.
String selectionFileBase(String name) {
  final safe = fileNameSafe(name);
  return safe.isEmpty ? 'PanDive' : '$safe - PanDive';
}
