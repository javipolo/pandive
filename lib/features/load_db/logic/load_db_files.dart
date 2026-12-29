/// File handling for the load screen: where a new logbook goes and how a
/// picked file is read. On Android/Linux files are copied to the app
/// documents; on web there is one logbook, [webDbPath], in IndexedDB.
library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/db/open/sqlite_open.dart';
import 'package:pandive/core/platform.dart';

/// The single logbook of the web version (browser file system).
const webDbPath = '/logbook.ddb';

/// Path for a brand-new logbook (unique name). Web keeps a single logbook
/// in the browser: the previous one is deleted (the user chose to replace it).
Future<String> newDbPath() async {
  if (isWeb) {
    await deleteDbFile(webDbPath);
    return webDbPath;
  }
  final name = 'logbook-${DateTime.now().millisecondsSinceEpoch}.ddb';
  final docs = (await getApplicationDocumentsDirectory()).path;
  return '$docs/$name';
}

/// Lets the user pick a .ddb and makes the app's own copy of it. Returns
/// the copy's path, or null if cancelled. Throws [InvalidLogbook] if it isn't a
/// logbook, leaving the current one alone.
Future<String?> pickDdbCopy() async {
  final res = await FilePicker.platform.pickFiles(withData: isWeb);
  if (res == null) return null;
  final file = res.files.single;
  if (isWeb) {
    final bytes = file.bytes;
    if (bytes == null) return null;
    await replaceLogbookFile(webDbPath, bytes);
    return webDbPath;
  }
  final path = file.path;
  if (path == null) return null;
  checkLogbookFile(path);
  // A new file: the picked one never overwrites a logbook already there.
  final dest = await newDbPath();
  await File(path).copy(dest);
  return dest;
}

/// Lets the user pick a text file (e.g. a .ssrf) and returns its content,
/// or null if cancelled.
Future<String?> pickTextFile() async {
  final res = await FilePicker.platform.pickFiles(withData: isWeb);
  if (res == null) return null;
  final file = res.files.single;
  if (isWeb) {
    final bytes = file.bytes;
    return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
  }
  final path = file.path;
  return path == null ? null : File(path).readAsString();
}
