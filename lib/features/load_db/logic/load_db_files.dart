/// File handling for the load screen: how a picked file is read, and the app's
/// own copy of it.
library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/storage/logbook_path.dart';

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
    final dest = await newDbPath();
    await replaceLogbookFile(dest, bytes);
    return dest;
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
