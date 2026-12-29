/// "Coordinate format" tool: shows how many sites use each style and
/// converts the whole logbook to decimal degrees or to DiveMate's DMS.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/geo/coords.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/l10n/app_localizations.dart';

Future<void> runCoordsTool(BuildContext context, DivemateDb db) async {
  final t = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final counts = db.coordStyleCounts();
  final dms = counts[CoordStyle.dms]!;
  final decimal = counts[CoordStyle.decimal]!;
  if (dms + decimal == 0) {
    messenger.showSnackBar(SnackBar(content: Text(t.coordsNone)));
    return;
  }
  final to = await showDialog<CoordStyle>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.coordsTool),
      content: Text(t.coordsSummary(dms, decimal)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t.cancel)),
        if (dms > 0)
          TextButton(
              onPressed: () => Navigator.pop(ctx, CoordStyle.decimal),
              child: Text(t.coordsToDecimal)),
        if (decimal > 0)
          TextButton(
              onPressed: () => Navigator.pop(ctx, CoordStyle.dms),
              child: Text(t.coordsToDms)),
      ],
    ),
  );
  if (to == null || !context.mounted) return;
  final n = await withProgress(
      context, t.coordsConverting, () async => db.convertCoordinates(to));
  bumpDataRevision();
  messenger.showSnackBar(SnackBar(content: Text(t.coordsResult(n))));
}
