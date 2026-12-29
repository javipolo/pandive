/// Long batches of writes that don't freeze the app.
library;

import 'package:pandive/core/db/divemate_db.dart';

/// Runs [write] on each of [items] and returns how many it returned true for.
/// Goes in chunks of [chunk] items, each in one transaction of [db] (committing
/// every statement separately is far slower), and yields the thread in between:
/// the UI keeps painting and Android doesn't show "app not responding". After
/// each chunk it reports the items done so far to [onProgress].
Future<int> writeInChunks<T>(
  DivemateDb db,
  List<T> items,
  bool Function(T item) write, {
  int chunk = 25,
  void Function(int done, int total)? onProgress,
}) async {
  var written = 0;
  for (var i = 0; i < items.length; i += chunk) {
    final part = items.sublist(i, (i + chunk).clamp(0, items.length));
    written += db.inTransaction(() => part.where(write).length);
    onProgress?.call(i + part.length, items.length);
    await Future<void>.delayed(Duration.zero);
  }
  return written;
}
