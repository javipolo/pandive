part of '../divemate_db.dart';

/// Dive buddies (Buddy table). We store the name in FirstName.
extension DivemateDbBuddies on DivemateDb {
  /// `Logbook L` rows that reference buddy [id] (SQL) via BuddyIDs.
  static String _hasBuddy(String id) =>
      "(',' || IFNULL(L.BuddyIDs,'') || ',') LIKE ('%,' || $id || ',%')";

  /// Buddy list, alphabetical, with dive count and date of the last one.
  List<Buddy> listBuddies() {
    final where = '${_live('L')} AND ${_hasBuddy('B.ID')}';
    final rows = _db.select(
      'SELECT B.ID, B.FirstName, B.LastName, '
      '(SELECT COUNT(*) FROM Logbook L WHERE $where) AS dives, '
      '(SELECT MAX(L.Divedate) FROM Logbook L WHERE $where) AS lastdive '
      'FROM Buddy B',
    );
    return [
      for (final r in rows)
        Buddy(
          id: r['ID'] as int,
          name: _buddyName(r),
          diveCount: (r['dives'] as int?) ?? 0,
          lastDive: DateTime.tryParse(_str(r['lastdive']) ?? ''),
        ),
    ]..sort((a, b) => compareFold(a.name, b.name));
  }

  List<Dive> listDivesByBuddy(int buddyId) =>
      _divesWhere(_hasBuddy('?'), [buddyId]);

  /// Fills `BuddyIDs` of the owner's dives that have `Buddy` text
  /// but empty `BuddyIDs` (old DiveMate dives, which only stored the
  /// name). The text may be a CSV of several names; creates the missing ones.
  /// Returns how many dives were updated.
  int backfillBuddyIds() => inTransaction(() {
        final rows = _db.select(
          'SELECT ID, Buddy FROM Logbook WHERE ${_live()} '
          "AND TRIM(IFNULL(Buddy,'')) != '' AND TRIM(IFNULL(BuddyIDs,'')) = ''");
        var n = 0;
        for (final r in rows) {
          final ids = <int>{
            for (final name in (_str(r['Buddy']) ?? '').split(','))
              if (name.trim().isNotEmpty) findOrCreateBuddy(name.trim())
          };
          if (ids.isEmpty) continue;
          updateDive(r['ID'] as int, {'BuddyIDs': ids.join(',')});
          n++;
        }
        return n;
      });

  /// Deletes buddies that no trip or dive refers to, not even a dive in the
  /// trash (it can still be restored) or another diver's. Returns how many.
  int purgeUnusedBuddies() {
    _db.execute('DELETE FROM Buddy WHERE '
        'ID NOT IN (SELECT BuddyId FROM PandiveTripBuddy) AND '
        'NOT EXISTS (SELECT 1 FROM Logbook L WHERE ${_hasBuddy('Buddy.ID')})');
    return _db.updatedRows;
  }

  /// Finds a buddy by name (case-insensitive) or creates it. Returns its ID.
  int findOrCreateBuddy(String name) {
    final n = name.trim();
    final found = _db.select(
      'SELECT ID FROM Buddy WHERE '
      "TRIM(IFNULL(FirstName,'') || ' ' || IFNULL(LastName,'')) = ? COLLATE SAMENAME",
      [n],
    );
    if (found.isNotEmpty) return found.first['ID'] as int;
    _db.execute(
      'INSERT INTO Buddy (FirstName, UUID, Updated) VALUES (?,?,?)',
      [n, _uuid(), _nowStamp()],
    );
    final id = _db.lastInsertRowId;
    _unlinkBuddy(id); // SQLite may reuse an ID that dives still refer to
    return id;
  }

  void renameBuddy(int id, String name) => inTransaction(() {
        final old = _db.select(
            'SELECT FirstName, LastName FROM Buddy WHERE ID=?', [id]);
        if (old.isEmpty) return;
        _db.execute(
          'UPDATE Buddy SET FirstName=?, LastName=NULL, Updated=? WHERE ID=?',
          [name.trim(), _nowStamp(), id],
        );
        _refreshBuddyNames(id, was: [_buddyName(old.first)]);
      });

  /// Rebuilds the `Logbook.Buddy` text of the dives that reference
  /// buddy [id] (via BuddyIDs), to reflect its current name instead of [was]
  /// (the names it replaces).
  /// Names written only as text stay.
  void _refreshBuddyNames(int id, {required Iterable<String> was}) {
    final replaced = {for (final n in was) n.toLowerCase()};
    final rows = _db.select(
      'SELECT ID, Buddy, BuddyIDs FROM Logbook L WHERE ${_hasBuddy('?')}',
      [id],
    );
    if (rows.isEmpty) return;
    final names = {for (final b in listBuddies()) b.id: b.name};
    final now = _nowStamp();
    for (final r in rows) {
      final text = _buddyText([
        for (final i in _parseIds(r['BuddyIDs']))
          if (names[i] != _noName) ?names[i],
      ], [
        for (final n in (_str(r['Buddy']) ?? '').split(','))
          if (!replaced.contains(n.trim().toLowerCase())) n,
      ]);
      _db.execute('UPDATE Logbook SET Buddy=?, Updated=? WHERE ID=?',
          [text.isEmpty ? null : text, now, r['ID']]);
    }
  }

  /// Deletes a buddy. The dives keep the name as text.
  void deleteBuddy(int id) => inTransaction(() {
        _unlinkBuddy(id);
        _db.execute('DELETE FROM Buddy WHERE ID=?', [id]);
      });

  void _unlinkBuddy(int id) {
    final rows = _db.select(
        'SELECT ID, BuddyIDs FROM Logbook L WHERE ${_hasBuddy('?')}', [id]);
    for (final r in rows) {
      final others = _parseIds(r['BuddyIDs']).where((b) => b != id);
      updateDive(r['ID'] as int,
          {'BuddyIDs': others.isEmpty ? null : others.join(',')});
    }
    _db.execute('DELETE FROM PandiveTripBuddy WHERE BuddyId = ?', [id]);
  }

  /// Buddies of a dive (per Logbook.BuddyIDs).
  List<Buddy> diveBuddies(int diveId) {
    final rows = _db.select('SELECT BuddyIDs FROM Logbook WHERE ID=?', [diveId]);
    if (rows.isEmpty) return [];
    final ids = _parseIds(rows.first['BuddyIDs']);
    if (ids.isEmpty) return [];
    // Only those buddies (no counts): listBuddies() walks the whole logbook
    // for each buddy (~150 ms) and this is called per dive when
    // exporting/importing.
    final found = _db.select(
      'SELECT ID, FirstName, LastName FROM Buddy '
      'WHERE ID IN (${List.filled(ids.length, '?').join(',')})',
      ids,
    );
    return [for (final r in found) Buddy(id: r['ID'] as int, name: _buddyName(r))]
      ..sort((a, b) => compareFold(a.name, b.name));
  }

  /// Adds [names] as buddies of the dive (creating the missing ones) without
  /// removing the existing ones, not even those written only as text. Updates
  /// BuddyIDs and the Buddy text.
  void addDiveBuddies(int diveId, List<String> names) => inTransaction(() {
        final linked = {for (final b in diveBuddies(diveId)) b.id: b.name};
        for (final n in names) {
          final name = n.trim();
          if (name.isEmpty) continue;
          linked[findOrCreateBuddy(name)] = name;
        }
        if (linked.isEmpty) return;
        updateDive(diveId, {
          'BuddyIDs': linked.keys.join(','),
          'Buddy': _buddyText(
              linked.values, [_str(_logbookValue(diveId, 'Buddy'))]),
        });
      });

  /// The Buddy text of a dive: the [linked] buddies plus the names in [texts]
  /// (other Buddy values) that aren't among them.
  String _buddyText(Iterable<String> linked, Iterable<String?> texts) {
    final names = {for (final n in linked) n.toLowerCase(): n};
    for (final text in texts) {
      for (final n in (text ?? '').split(',')) {
        final name = n.trim();
        if (name.isNotEmpty) names.putIfAbsent(name.toLowerCase(), () => name);
      }
    }
    return names.values.join(', ');
  }
}

