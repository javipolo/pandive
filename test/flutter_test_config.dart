import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:sqlite3/open.dart';

/// Runs before every test file: hosts without the SQLite development package
/// only have libsqlite3.so.0, not the unversioned name the package looks for.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (Platform.isLinux) {
    open.overrideFor(OperatingSystem.linux, () {
      try {
        return DynamicLibrary.open('libsqlite3.so.0');
      } on ArgumentError {
        return DynamicLibrary.open('libsqlite3.so');
      }
    });
  }
  await testMain();
}
