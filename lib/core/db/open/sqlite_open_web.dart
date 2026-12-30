/// Browser SQLite (WASM). Files live in IndexedDB (sqlite3's
/// [IndexedDbFileSystem]: an in-memory cache flushed to IndexedDB in the
/// background), so the logbook survives a reload. If IndexedDB isn't
/// available (some private modes) it falls back to memory only. The page
/// loads `sqlite3.wasm` from `web/`.
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:sqlite3/wasm.dart';
import 'package:web/web.dart' as web;

WasmSqlite3? _sqlite;
late VirtualFileSystem _fs;
IndexedDbFileSystem? _idb;

/// Loads the WASM module and the file system once (call before opening).
Future<void> initSqlite() async {
  if (_sqlite != null) return;
  final s = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
  try {
    _fs = _idb = await IndexedDbFileSystem.open(dbName: 'pandive');
    // Ask the browser not to evict our data under storage pressure.
    web.window.navigator.storage.persist().toDart.ignore();
  } catch (e) {
    web.console.warn('No IndexedDB, the logbook will not be kept: $e'.toJS);
    _fs = InMemoryFileSystem();
  }
  s.registerVirtualFileSystem(_fs, makeDefault: true);
  _sqlite = s;
}

/// Do the files outlive the page? Not without IndexedDB.
bool get dbStorageKept => _idb != null;

WasmSqlite3 get _s =>
    _sqlite ?? (throw StateError('initSqlite() was not called'));

/// Is there a database file at [path]?
bool dbFileExists(String path) => _fs.xAccess(path, 0) != 0;

/// Opens [path] in the browser file system.
CommonDatabase openSqlite(String path,
    {bool readOnly = false, bool create = false}) {
  if (!create && !dbFileExists(path)) {
    throw StateError('No such file: $path');
  }
  return _s.open(
    path,
    mode: create
        ? OpenMode.readWriteCreate
        : (readOnly ? OpenMode.readOnly : OpenMode.readWrite),
  );
}

/// Path for a scratch database file (root of the browser file system).
String tempDbPath(String name) => '/$name';

/// Whole content of the file [path].
Future<Uint8List> readDbFile(String path) async {
  if (!dbFileExists(path)) throw StateError('No such file: $path');
  final f = _fs
      .xOpen(Sqlite3Filename(path), SqlFlag.SQLITE_OPEN_READONLY)
      .file;
  try {
    final bytes = Uint8List(f.xFileSize());
    f.xRead(bytes, 0);
    return bytes;
  } finally {
    f.xClose();
  }
}

/// Stores [bytes] as the file [path] (replacing it) and waits until it is
/// in IndexedDB.
Future<void> writeDbFile(String path, List<int> bytes) async {
  if (dbFileExists(path)) _fs.xDelete(path, 0);
  final f = _fs
      .xOpen(Sqlite3Filename(path),
          SqlFlag.SQLITE_OPEN_CREATE | SqlFlag.SQLITE_OPEN_READWRITE)
      .file;
  try {
    f.xWrite(Uint8List.fromList(bytes), 0);
  } finally {
    f.xClose();
  }
  await _idb?.flush();
}

/// Moves [from] over [to].
Future<void> moveDbFile(String from, String to) async {
  await writeDbFile(to, await readDbFile(from));
  await deleteDbFile(from);
}

Future<void> deleteDbFile(String path) async {
  if (dbFileExists(path)) _fs.xDelete(path, 0);
  await _idb?.flush();
}
