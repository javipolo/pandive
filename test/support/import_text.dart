import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/ssi_csv_import.dart';
import 'package:pandive/core/import/subsurface_import.dart';

/// Imports all the dives of [xml]. Returns how many were added.
Future<int> importSubsurfaceXml(DivemateDb db, String xml) =>
    openDiveXml(xml).importInto(db);

/// Imports the dives of the SSI [csv] that aren't in [db]: how many were
/// added, were already there and couldn't be read.
Future<({int added, int duplicates, int skipped})> importSsiCsv(
    DivemateDb db, String csv) async {
  final plan = planSsiImport(db, csv);
  final r = await applySsiChanges(db, insert: [
    for (final e in plan.entries)
      if (!e.duplicate) e.dive,
  ]);
  return (
    added: r.added,
    duplicates: plan.entries.length - r.added,
    skipped: plan.skipped,
  );
}
