part of '../divemate_db.dart';

/// Writes: editing and creating dives (follows DiveMate conventions).
extension DivemateDbWrites on DivemateDb {
  /// Updates raw Logbook columns of a dive and its `Updated`. Throws
  /// [ArgumentError] for one outside the allowlist. Screens go through [updateDiveFromDraft] or a
  /// setter instead.
  void updateDive(int id, Map<String, Object?> fields) {
    if (fields.isEmpty) return;
    final cols = fields.keys.toList();
    for (final c in cols) {
      if (!_editableColumns.contains(c)) {
        throw ArgumentError.value(c, 'fields', 'not an editable column');
      }
    }
    final sets = [for (final c in cols) '$c = ?', 'Updated = ?'];
    final params = <Object?>[for (final c in cols) fields[c], _nowStamp(), id];
    _db.execute('UPDATE Logbook SET ${sets.join(', ')} WHERE ID = ?', params);
  }

  /// Marks dives as deleted (Status=2, DiveMate convention).
  void deleteDives(List<int> ids) => inTransaction(() {
        final now = _nowStamp();
        for (final id in ids) {
          _db.execute('UPDATE Logbook SET Status=2, Updated=? WHERE ID=?', [now, id]);
        }
      });

  /// Restores deleted dives (Status=2 -> 1). Inverse of deleteDives.
  void restoreDives(List<int> ids) => inTransaction(() {
        final now = _nowStamp();
        for (final id in ids) {
          _db.execute('UPDATE Logbook SET Status=1, Updated=? WHERE ID=?', [now, id]);
        }
      });

  /// Sets the date/time of a dive (for batch adjustments).
  void setDiveDateTime(int id, DateTime dt) {
    updateDive(id, {'Divedate': _sqlDate(dt), 'Entrytime': _sqlTime(dt)});
  }

  /// Removes rows associated with a LogID (cylinders, gas, extras, tags). Used
  /// when creating a new dive in case SQLite reuses an ID and it inherits
  /// orphan rows from an earlier dive.
  void _clearDiveAssoc(int id) {
    _db.execute('DELETE FROM Tank WHERE LogID=?', [id]);
    for (final tbl in ['PandiveDiveTag', 'PandiveGas', 'PandiveSampleExtra']) {
      _db.execute('DELETE FROM $tbl WHERE DiveId=?', [id]);
    }
  }

  /// Deletes orphan rows: cylinders and per-dive data whose LogID/DiveId doesn't
  /// match any dive. Returns how many cylinders were removed.
  int purgeOrphanData() => inTransaction(() {
        final n = (_db.select('SELECT COUNT(*) c FROM Tank '
                'WHERE LogID NOT IN (SELECT ID FROM Logbook)').first['c'] as int?) ??
            0;
        _db.execute('DELETE FROM Tank WHERE LogID NOT IN (SELECT ID FROM Logbook)');
        for (final tbl in ['PandiveDiveTag', 'PandiveGas', 'PandiveSampleExtra']) {
          _db.execute(
              'DELETE FROM $tbl WHERE DiveId NOT IN (SELECT ID FROM Logbook)');
        }
        return n;
      });

  /// Deletes dives PERMANENTLY (row + associated data). Irreversible;
  /// allows importing them again from the computer/.ddb.
  void purgeDives(List<int> ids) => inTransaction(() {
        for (final id in ids) {
          _clearDiveAssoc(id);
          _db.execute('DELETE FROM Logbook WHERE ID=?', [id]);
        }
      });

  /// Inserts a dive with its identity (number, by default the next one; owner,
  /// UUID, stamps) and the given data [columns]. Returns its ID. The one insert
  /// that the editor, the download, the imports and the copies go through.
  int _insertDive(DateTime? when, Map<String, Object?> columns, {int? number}) {
    final all = <String, Object?>{
      'Number': number ?? nextDiveNumber(),
      'Divedate': when == null ? null : _sqlDate(when),
      'Entrytime': when == null ? null : _sqlTime(when),
      'DiverID': ownerId ?? 1,
      'UUID': _uuid(),
      'Updated': _nowStamp(),
      'Status': 1,
      ...columns,
    };
    _db.execute(
        'INSERT INTO Logbook (${all.keys.join(', ')}) '
        'VALUES (${List.filled(all.length, '?').join(', ')})',
        [...all.values]);
    final id = _db.lastInsertRowId;
    _clearDiveAssoc(id); // SQLite may reuse an ID that left orphan rows
    return id;
  }
}
