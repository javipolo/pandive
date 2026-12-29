/// Copies dives from another .ddb into our own logbook (e.g. handing the trip to
/// a buddy without a computer), leaving out those already there.
library;

import 'package:pandive/core/db/chunked_writes.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/dive_import_row.dart';

/// Import summary: added, ignored for matching the time of an
/// existing one, not selected, and new sites/buddies created.
class DdbImportResult {
  final int imported;
  final int duplicates;
  final int notSelected;
  final int newSites;
  final int newBuddies;
  const DdbImportResult({
    required this.imported,
    required this.duplicates,
    required this.notSelected,
    required this.newSites,
    required this.newBuddies,
  });
}

/// Dated dives of [from] (their key is the ID there), marking those already in
/// [to].
List<DiveImportRow> planDdbImport(
        {required DivemateDb from, required DivemateDb to}) =>
    [
      for (final d in from.listDives())
        if (d.date != null)
          DiveImportRow(
              key: d.id,
              when: d.date!,
              place: d.place,
              country: d.country,
              minutes: d.durationMin,
              maxDepth: d.maxDepth,
              duplicate: to.hasDiveAt(d.date!)),
    ];

/// Imports the dives of [from] into [to] (only those in [only] if given).
/// Those matching the date/time of an existing one are ignored.
Future<DdbImportResult> importDivesFromDb(
    {required DivemateDb from,
    required DivemateDb to,
    Set<int>? only,
    void Function(int done, int total)? onProgress}) async {
  final all = planDdbImport(from: from, to: to);
  final sitesBefore = to.listSites().length;
  final buddiesBefore = to.listBuddies().length;
  final chosen = [
    for (final e in all)
      if (only == null || only.contains(e.key)) e,
  ];
  final imported = await writeInChunks(
      to,
      chosen,
      // Checked again here: the file itself may have two at the same time.
      (d) => !to.hasDiveAt(d.when) && to.copyDiveFrom(from, d.key) != null,
      onProgress: onProgress);
  if (imported > 0) {
    to.fillMissingFigures(); // DiveMate files lack some
    to.autoRenumber();
  }
  return DdbImportResult(
    imported: imported,
    duplicates: chosen.length - imported,
    notSelected: all.length - chosen.length,
    newSites: to.listSites().length - sitesBefore,
    newBuddies: to.listBuddies().length - buddiesBefore,
  );
}
