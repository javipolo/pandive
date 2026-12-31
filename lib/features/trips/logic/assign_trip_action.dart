/// "Assign to trip" dialog: pick an existing trip or create a new one and
/// assign the selected dives to it. Returns true if it assigned.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/widgets/dialogs/name_dialog.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/l10n/app_localizations.dart';

Future<bool> runAssignToTrip(
    BuildContext context, DivemateDb db, List<int> diveIds) async {
  if (diveIds.isEmpty) return false;
  final t = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final trips = db.listTrips();

  final pick = await showDialog<({int? tripId})>( // null ID = a new one
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(t.assignToTrip),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, (tripId: null)),
          child: Row(children: [
            const Icon(Icons.add),
            const SizedBox(width: 12),
            Text(t.newTrip),
          ]),
        ),
        for (final tr in trips)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, (tripId: tr.id)),
            child: Text(tr.name),
          ),
      ],
    ),
  );
  if (pick == null || !context.mounted) return false;

  var name = '';
  if (pick.tripId == null) {
    name = await nameDialog(context, t.newTrip) ?? '';
    if (name.isEmpty || !context.mounted) return false;
  }
  return reportSaveErrors(context, () {
    db.inTransaction(() =>
        db.assignDivesToTrip(pick.tripId ?? db.createTrip(name), diveIds));
    bumpDataRevision();
    messenger.showSnackBar(SnackBar(content: Text(t.tripAssigned)));
  });
}
