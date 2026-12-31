part of '../divemate_db.dart';

const _kRepeatGear = 'repeatGear';

/// Weight, suit and undersuit: new dives repeat those of an earlier one, so
/// they only have to be entered when they change. `PandiveGearAuto` marks the
/// dives where they were repeated and not entered (or changed) by the user.
extension DivemateDbGear on DivemateDb {
  /// Older gear isn't repeated: it says little about today's.
  static const _gearMaxAge = Duration(days: 365);

  /// Whether new dives repeat it (on unless turned off in Settings). Kept in the
  /// logbook: it goes along with it to other devices.
  bool get repeatsGear => _metaGet(_kRepeatGear) != '0';

  void setRepeatsGear(bool on) {
    _metaSet(_kRepeatGear, on ? '1' : '0');
    _touchLastWrite();
  }

  /// The gear to repeat in a dive at [when]: that of the last dive before it of
  /// type [diveType] or, if there is none, of any type. Dives without gear
  /// don't count. Null if there is nothing to repeat or it's off. [except]: the dive itself.
  DiveGear? gearToRepeat(DateTime when, {String? diveType, int? except}) {
    if (!repeatsGear) return null;
    final rows = _db.select(
      'SELECT Weight, Divesuit, PandiveUndersuit FROM Logbook '
      'WHERE ${_live()} AND ID IS NOT ?1 '
      "AND (CAST(Weight AS REAL) > 0 OR TRIM(IFNULL(Divesuit, '')) != '' "
      "OR TRIM(IFNULL(PandiveUndersuit, '')) != '') "
      "AND Divedate || ' ' || IFNULL(Entrytime, '') < ?2 AND Divedate >= ?3 "
      'ORDER BY CASE WHEN Divetype = ?4 COLLATE SAMENAME THEN 0 ELSE 1 END, '
      'Divedate DESC, Entrytime DESC LIMIT 1',
      [
        except,
        '${_sqlDate(when)} ${_sqlTime(when)}',
        _sqlDate(when.subtract(_gearMaxAge)),
        diveType,
      ],
    );
    return rows.isEmpty ? null : _gearFromRow(rows.first);
  }

  /// Repeats in dive [id] the gear of an earlier one, if there is any.
  void _repeatGear(int id) {
    final dive = getDive(id);
    final when = dive?.date;
    if (dive == null || when == null) return;
    final gear = gearToRepeat(when, diveType: dive.diveType, except: id);
    if (gear == null || gear == dive.gear) return;
    updateDive(id, {..._gearColumns(gear), 'PandiveGearAuto': 1});
  }

  /// After a change of type: the ones among [diveIds] with repeated gear take
  /// that of their new type. What the user entered isn't touched.
  void _refreshRepeatedGear(Iterable<int> diveIds) {
    final dives = [
      for (final id in diveIds)
        if (getDive(id) case final d? when d.gearRepeated && d.date != null) d,
    ]..sort((a, b) => a.date!.compareTo(b.date!));
    for (final d in dives) {
      _repeatGear(d.id);
    }
  }

  /// Writes in [diveIds] what the user changed from [before] to [after] and
  /// leaves the rest as each dive has it. Returns how many dives it wrote.
  int setDivesGear(Iterable<int> diveIds, DiveGear before, DiveGear after) =>
      inTransaction(() {
        final old = _gearColumns(before);
        final changed = {
          for (final e in _gearColumns(after).entries)
            if (e.value != old[e.key]) e.key: e.value,
        };
        if (changed.isEmpty) return 0;
        for (final id in diveIds) {
          updateDive(id, {...changed, 'PandiveGearAuto': null});
        }
        return diveIds.length;
      });

  Map<String, Object?> _gearColumns(DiveGear g) => {
        'Weight': g.weight,
        'Divesuit': g.suit,
        'PandiveUndersuit': g.undersuit,
      };

  /// Suits logged so far, the last one used first.
  List<String> usedSuits() => _usedNames('Divesuit');
  List<String> usedUndersuits() => _usedNames('PandiveUndersuit');

  List<String> _usedNames(String column) => [
        for (final r in _db.select(
            'SELECT TRIM($column) name FROM Logbook WHERE ${_live()} '
            "AND TRIM(IFNULL($column, '')) != '' "
            'GROUP BY TRIM($column) COLLATE SAMENAME '
            'ORDER BY MAX(Divedate) DESC'))
          r['name'] as String,
      ];
}

DiveGear _gearFromRow(Row r) {
  final weight = _num(r['Weight']);
  return DiveGear(
    weight: (weight ?? 0) > 0 ? weight : null,
    suit: _str(r['Divesuit']),
    undersuit: _str(r['PandiveUndersuit']),
  );
}
