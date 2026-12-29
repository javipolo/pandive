import 'package:sqlite3/sqlite3.dart';

/// Turns the (closed) .ddb at [path] into one as DiveMate writes it: without
/// any of Pandive's own tables, columns or triggers.
void stripPandive(String path) {
  final db = sqlite3.open(path);
  List<String> names(String type) => [
        for (final r in db.select(
            'SELECT name FROM sqlite_master WHERE type = ? '
            "AND name LIKE 'pandive%'",
            [type]))
          r['name'] as String,
      ];
  for (final t in names('trigger')) {
    db.execute('DROP TRIGGER "$t"');
  }
  for (final t in names('table')) {
    db.execute('DROP TABLE "$t"');
  }
  for (final r in db.select("SELECT name FROM pragma_table_info('Logbook') "
      "WHERE name LIKE 'Pandive%'")) {
    db.execute('ALTER TABLE Logbook DROP COLUMN "${r['name']}"');
  }
  db.dispose();
}
