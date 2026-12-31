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

/// Saves the [picked] dives of a download, and leaves the rest out for good:
/// [lastFingerprint], the device's most recent dive, is where the next download
/// stops. Not called when leaving with "back", so the device offers them again.
/// Returns the IDs of those added.
Future<List<int>> applyDownloadSelection(
  DivemateDb db,
  List<DownloadedDive> picked, {
  required String deviceId,
  required String? lastFingerprint,
  String? computer,
  void Function(int done, int total)? onProgress,
}) async {
  final added = <int>[];
  await writeInChunks(db, picked, onProgress: onProgress, (d) {
    final id = db.importDownloaded(d, computer: computer);
    if (id != null) added.add(id);
    return id != null;
  });
  if (added.isNotEmpty) db.autoRenumber();
  if (lastFingerprint != null) db.setFingerprintFor(deviceId, lastFingerprint);
  return added;
}
