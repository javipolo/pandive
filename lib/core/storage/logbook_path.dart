/// Where the app keeps its logbook.
library;

import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/platform.dart';

/// Path for another logbook: a new file in the app documents. The web keeps a
/// single one in the browser (IndexedDB), so there it's always the same path and
/// writing to it replaces the current logbook.
Future<String> newDbPath() async {
  if (isWeb) return '/logbook.ddb';
  final docs = (await getApplicationDocumentsDirectory()).path;
  return '$docs/logbook-${DateTime.now().millisecondsSinceEpoch}.ddb';
}
