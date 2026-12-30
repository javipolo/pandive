/// The dives of a download still to be saved, and saving the ones picked.
library;

import 'package:pandive/core/db/chunked_writes.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';

/// Those of [dives] the logbook doesn't have yet.
List<DownloadedDive> newDownloads(DivemateDb db, List<DownloadedDive> dives) => [
      for (final d in dives)
        if (d.datetime == null || !db.hasDiveAt(d.datetime!)) d,
    ];

/// Applies the selection: saves the ticked ones and DISCARDS the unticked ones at once.
/// Advances the fingerprint to the device's most recent (so they aren't downloaded again).
/// Leaving with "back" (without saving) doesn't advance the fingerprint, and the device
/// offers them again on the next download. Returns how many were added.
Future<int> applyDownloadSelection({
  required DivemateDb db,
  required String deviceId,
  required List<DownloadedDive> items,
  required Set<String> selected,
  required List<DownloadedDive> deviceDives,
  String? computer,
  void Function(int done, int total)? onProgress,
}) async {
  final added = await writeInChunks(db, items, onProgress: onProgress,
      (d) =>
          selected.contains(d.fingerprint) &&
          db.importDownloaded(d, computer: computer));
  if (added > 0) db.autoRenumber();
  if (deviceDives.isNotEmpty) {
    db.setFingerprintFor(deviceId, deviceDives.first.fingerprint);
  }
  return added;
}
