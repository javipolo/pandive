part of '../divemate_db.dart';

/// Aggregates: statistics.
extension DivemateDbStats on DivemateDb {
  /// The owner's aggregate statistics. If [ids] is not null, only those
  /// dives (for the stats of a selection); same template and calculations.
  LogbookStats computeStats({Iterable<int>? ids}) {
    final filter =
        ids == null ? _live() : '${_live()} AND ID IN (${ids.join(',')})';
    // Only plausible temperature readings (e.g. -300 = "no reading").
    const tempOk = 'Watertemp > -50 AND Watertemp < 60';
    // PandiveSac is our own column; it may be missing (e.g. DB opened read-only).
    final sacCols = _hasColumn('Logbook', 'PandiveSac')
        ? 'MAX(CASE WHEN PandiveSac > 0 THEN PandiveSac END) sacmax, '
            'MIN(CASE WHEN PandiveSac > 0 THEN PandiveSac END) sacmin, '
            'AVG(CASE WHEN PandiveSac > 0 THEN PandiveSac END) sacavg, '
        : 'NULL sacmax, NULL sacmin, NULL sacavg, ';
    final agg = _db.select(
      'SELECT COUNT(*) n, '
      '       COALESCE(SUM(Divetime),0) mins, '
      '       MAX(Divetime) maxmin, '
      '       AVG(Divetime) avgmin, '
      '       MAX(Depth) maxd, '
      '       AVG(NULLIF(DepthAvg,0)) avgd, '
      '       $sacCols'
      '       MAX(CASE WHEN $tempOk THEN Watertemp END) tmax, '
      '       MIN(CASE WHEN $tempOk THEN Watertemp END) tmin, '
      '       AVG(CASE WHEN $tempOk THEN Watertemp END) avgtemp, '
      '       MIN(Divedate) first, MAX(Divedate) last '
      'FROM Logbook WHERE $filter',
    ).first;

    final perYear = <int, int>{};
    for (final r in _db.select(
      "SELECT CAST(strftime('%Y', Divedate) AS INTEGER) y, COUNT(*) c "
      'FROM Logbook WHERE $filter AND Divedate IS NOT NULL '
      'GROUP BY y ORDER BY y',
    )) {
      final y = r['y'] as int?;
      if (y != null) perYear[y] = (r['c'] as int?) ?? 0;
    }

    final deco = _decoFigures(filter);
    final buddyIds = <int>{
      for (final r in _db.select('SELECT BuddyIDs FROM Logbook WHERE $filter'))
        ..._parseIds(r['BuddyIDs']),
    };
    double? highest(double Function(_DecoFigures) of) {
      final top = deco.map(of).fold(0.0, max);
      return top > 0 ? top : null;
    }

    return LogbookStats(
      totalDives: (agg['n'] as int?) ?? 0,
      buddiesCount: buddyIds.length,
      totalMinutes: _num(agg['mins']) ?? 0,
      maxDiveMinutes: _num(agg['maxmin']),
      avgDiveMinutes: _num(agg['avgmin']),
      maxDepth: _num(agg['maxd']),
      avgDepth: _num(agg['avgd']),
      rmvMax: _num(agg['sacmax']),
      rmvMin: _num(agg['sacmin']),
      rmvAvg: _num(agg['sacavg']),
      tempMax: _num(agg['tmax']),
      tempMin: _num(agg['tmin']),
      avgWaterTemp: _num(agg['avgtemp']),
      decoDives: deco.length,
      maxTts: highest((d) => d.maxTts)?.round(),
      maxCeiling: highest((d) => d.maxCeiling),
      maxCeilingMinutes: highest((d) => d.ceilingMinutes),
      firstDive: _parseDate(_str(agg['first']), null),
      lastDive: _parseDate(_str(agg['last']), null),
      divesPerYear: perYear,
    );
  }

  /// What the profile says about the deco of each dive that had it, among
  /// those that satisfy [filter]. Only these are decoded, not the whole logbook.
  List<_DecoFigures> _decoFigures(String filter) {
    // Dives downloaded before Deco was stored don't have it: see their profile.
    final rows = _db.select('SELECT ID, Divedate, Entrytime, Place, Deco, '
        'CASE WHEN Deco IS NULL THEN Profile4 END p4 '
        'FROM Logbook WHERE $filter AND (Deco = 1 OR Deco IS NULL)');
    return [
      for (final r in rows)
        if ((r['Deco'] ?? _decoFlag(_str(r['p4']))) == 1)
          _DecoFigures.of(r, diveProfile(r['ID'] as int)),
    ];
  }

  /// The owner's personal records: deepest, longest and coldest dive.
  PersonalRecords personalRecords() {
    DiveRecord? top(String col, String order, String extra) {
      final rows = _db.select(
        "SELECT ID, $col v, Divedate, Entrytime, Place FROM Logbook "
        "WHERE ${_live()} AND $extra "
        "ORDER BY $order LIMIT 1");
      if (rows.isEmpty) return null;
      final v = _num(rows.first['v']);
      return v == null ? null : _record(rows.first, v);
    }

    final deco = _decoFigures(_live());
    DiveRecord? topDeco(double Function(_DecoFigures) of) {
      _DecoFigures? best;
      for (final d in deco) {
        if (of(d) > (best == null ? 0 : of(best))) best = d;
      }
      return best == null ? null : _record(best.dive, of(best));
    }

    return PersonalRecords(
      deepest: top('Depth', 'Depth DESC', 'Depth > 0'),
      longest: top('Divetime', 'Divetime DESC', 'Divetime > 0'),
      coldest: top('Watertemp', 'Watertemp ASC', 'Watertemp > -50 AND Watertemp < 60'),
      highestTts: topDeco((d) => d.maxTts),
      longestCeiling: topDeco((d) => d.ceilingMinutes),
    );
  }
}

/// Deco figures of one dive; 0 where there is nothing.
class _DecoFigures {
  final Row dive; // ID, Divedate, Entrytime, Place
  final double maxTts; // min
  final double maxCeiling; // m
  final double ceilingMinutes; // time spent under a ceiling
  const _DecoFigures(
      this.dive, this.maxTts, this.maxCeiling, this.ceilingMinutes);

  factory _DecoFigures.of(Row dive, DiveProfile? p) {
    if (p == null) return _DecoFigures(dive, 0, 0, 0);
    return _DecoFigures(
      dive,
      p.tts.nonNulls.fold(0, max).toDouble(),
      p.ceiling.fold(0, max),
      p.ceiling.where((c) => c > 0).length * p.intervalSeconds / 60,
    );
  }
}

DiveRecord _record(Row r, double value) => DiveRecord(r['ID'] as int, value,
    _parseDate(_str(r['Divedate']), _str(r['Entrytime'])), _str(r['Place']));
