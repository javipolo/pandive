part of '../divemate_db.dart';

/// Configurable dive types, their cylinder template, tags and notes.
extension DivemateDbDiveTypes on DivemateDb {
  List<DiveType> listDiveTypes() {
    if (!_hasTable('PandiveDiveType')) return const [];
    final notes = _hasColumn('PandiveDiveType', 'Notes') ? 'Notes' : 'NULL';
    final rows =
        _db.select('SELECT Id, Name, $notes AS Notes FROM PandiveDiveType');
    return rows
        .map((r) => DiveType(
              id: r['Id'] as int,
              name: _str(r['Name']) ?? '',
              tanks: diveTypeTanks(r['Id'] as int),
              tags: diveTypeTags(r['Id'] as int),
              notes: _str(r['Notes']),
            ))
        .toList()
      ..sort((a, b) => compareFold(a.name, b.name));
  }

  /// Notes of the type called [name] (a dive holds its type's name).
  String? diveTypeNotes(String? name) {
    if (name == null) return null;
    final rows = _db.select(
        'SELECT Notes FROM PandiveDiveType WHERE Name COLLATE SAMENAME = ?',
        [name]);
    return rows.isEmpty ? null : _str(rows.first['Notes']);
  }

  /// Template cylinders of a type (name + litres + material; no pressures).
  List<Cylinder> diveTypeTanks(int typeId) {
    final rows = _db.select(
      'SELECT Litres, Material, Name FROM PandiveDiveTypeTank '
      'WHERE TypeId = ? ORDER BY SortOrd, Id',
      [typeId],
    );
    return rows
        .map((r) => Cylinder(
              name: _str(r['Name']),
              size: _num(r['Litres']),
              material: _materialFromInt(r['Material'] as int?),
            ))
        .toList();
  }

  /// Tags of a type (inherited by the dives of that type).
  List<Tag> diveTypeTags(int typeId) {
    if (!_hasTable('PandiveDiveTypeTag')) return const [];
    return _selectTags(
        'JOIN PandiveDiveTypeTag D ON D.TagId = T.Id WHERE D.TypeId = ?',
        [typeId]);
  }

  int createDiveType(String name, List<Cylinder> tanks,
          {Iterable<int> tagIds = const [], String? notes}) =>
      inTransaction(() {
        _db.execute(
            'INSERT INTO PandiveDiveType (Name, Notes) VALUES (?, ?)',
            [name.trim(), notes]);
        final id = _db.lastInsertRowId;
        _setDiveTypeTanks(id, tanks);
        _setDiveTypeTags(id, tagIds);
        return id;
      });

  /// Replaces the type's name, cylinders, tags and notes. Its dives hold the name, so
  /// renaming it renames it in them too.
  void updateDiveType(int id, String name, List<Cylinder> tanks,
          {required Iterable<int> tagIds, required String? notes}) =>
      inTransaction(() {
        _db.execute(
          'UPDATE Logbook SET Divetype = ?1, Updated = ?2 '
          'WHERE Divetype IS NOT ?1 AND Divetype COLLATE SAMENAME = '
          '(SELECT Name FROM PandiveDiveType WHERE Id = ?3)',
          [name.trim(), _nowStamp(), id],
        );
        _db.execute('UPDATE PandiveDiveType SET Name=?, Notes=? WHERE Id=?',
            [name.trim(), notes, id]);
        _setDiveTypeTanks(id, tanks);
        _setDiveTypeTags(id, tagIds);
      });

  void deleteDiveType(int id) => inTransaction(() {
        _db.execute('DELETE FROM PandiveDiveTypeTag WHERE TypeId=?', [id]);
        _db.execute('DELETE FROM PandiveDiveTypeTank WHERE TypeId=?', [id]);
        _db.execute('DELETE FROM PandiveDiveType WHERE Id=?', [id]);
      });

  void _setDiveTypeTanks(int typeId, List<Cylinder> tanks) {
    _db.execute('DELETE FROM PandiveDiveTypeTank WHERE TypeId=?', [typeId]);
    for (var i = 0; i < tanks.length; i++) {
      _db.execute(
        'INSERT INTO PandiveDiveTypeTank (TypeId, Litres, Material, SortOrd, '
        'Name) VALUES (?,?,?,?,?)',
        [typeId, tanks[i].size, _materialToInt(tanks[i].material), i,
          tanks[i].name],
      );
    }
  }

  void _setDiveTypeTags(int typeId, Iterable<int> tagIds) {
    _db.execute('DELETE FROM PandiveDiveTypeTag WHERE TypeId=?', [typeId]);
    for (final tagId in tagIds) {
      _db.execute(
        'INSERT OR IGNORE INTO PandiveDiveTypeTag (TypeId, TagId) VALUES (?,?)',
        [typeId, tagId],
      );
    }
  }
}
