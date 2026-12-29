/// Builds the .ddb files that are shared: some dives, or whole trips, copied
/// from the logbook into a new file.
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/chunked_writes.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';

/// [name] without the characters that file names can't have.
String fileNameSafe(String name) =>
    name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim();

/// Creates the temp file `<baseName>.ddb`, filled in by [write].
Future<File> buildTempDdb(
    String baseName, Future<void> Function(DivemateDb out) write) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$baseName.ddb');
  if (file.existsSync()) file.deleteSync();
  final out = DivemateDb.createEmpty(file.path);
  try {
    await write(out);
  } finally {
    out.close();
  }
  return file;
}

/// Copies [dives], keeping their numbers; those without a date are skipped.
/// [onCopied] gets the ID each one has in [to].
Future<void> copyDives(
    {required DivemateDb from,
    required DivemateDb to,
    required List<Dive> dives,
    bool withProfiles = false,
    void Function(int newId)? onCopied}) async {
  await writeInChunks(to, dives, (d) {
    final id = to.copyDiveFrom(from, d.id,
        number: d.number, withProfile: withProfiles);
    if (id != null) onCopied?.call(id);
    return id != null;
  });
}
