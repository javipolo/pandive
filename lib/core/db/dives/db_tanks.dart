part of '../divemate_db.dart';

/// Cylinders per dive, and the "my cylinders" presets.
extension DivemateDbTanks on DivemateDb {
  /// Replaces a dive's cylinders with [tanks] and recomputes the RMV.
  void setDiveTanks(int logId, List<Cylinder> tanks) => inTransaction(() {
        _db.execute('DELETE FROM Tank WHERE LogID = ?', [logId]);
        final now = _nowStamp();
        for (var i = 0; i < tanks.length; i++) {
          final t = tanks[i];
          _db.execute(
            'INSERT INTO Tank (LogID, TankID, SortOrd, Tanksize, Tanktype, PresS, '
            'PresE, O2, He, Name, UUID, Updated) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)',
            [
              logId, i, i, t.size, _materialToInt(t.material), t.pressureStart,
              t.pressureEnd, t.o2, t.he, t.name, _uuid(), now,
            ],
          );
        }
        recomputeRmv(logId);
      });

  /// Deletes blank cylinders: no size, no pressures and no mix other than air
  /// (unset O2 or 21 %, no helium), but only when the dive keeps another
  /// cylinder that does carry data. Mix-only cylinders (what computer imports
  /// write) hold the dive's gas and are kept. So is any cylinder at or before
  /// the highest per-sample gas index, since removing it would shift the
  /// indices. Returns how many cylinders were removed.
  int purgeBlankTanks() {
    final byDive = <int, List<Row>>{};
    for (final r in _db.select('SELECT ID, LogID, Tanksize, PresS, PresE, O2, He '
        'FROM Tank WHERE LogID IN (SELECT ID FROM Logbook WHERE ${_ofOwner()}) '
        'ORDER BY LogID, SortOrd, TankID')) {
      byDive.putIfAbsent(r['LogID'] as int, () => []).add(r);
    }
    final doomed = <int>[];
    byDive.forEach((logId, tanks) {
      final blank = [for (final t in tanks) _isBlankTank(t)];
      if (!blank.contains(false)) return; // nothing better to keep
      final gas = gasPerSample(logId) ?? const <int?>[];
      final maxIdx = gas.whereType<int>().fold(-1, max);
      for (var i = maxIdx + 1; i < tanks.length; i++) {
        if (blank[i]) doomed.add(tanks[i]['ID'] as int);
      }
    });
    if (doomed.isEmpty) return 0;
    inTransaction(() {
      for (final id in doomed) {
        _db.execute('DELETE FROM Tank WHERE ID = ?', [id]);
      }
    });
    return doomed.length;
  }

  /// Gas index per sample (from PandiveGas), or null if there is no data.
  List<int?>? gasPerSample(int diveId) {
    final gas = _sampleJson('PandiveGas', diveId);
    return gas is! List ? null : [for (final g in gas) (g as num?)?.toInt()];
  }

  /// Stores the gas index of each sample, if any of them has one.
  void _storeGasPerSample(int diveId, List<DiveSample> samples) {
    if (!samples.any((s) => s.gasIndex != null)) return;
    _db.execute('INSERT OR REPLACE INTO PandiveGas (DiveId, Json) VALUES (?,?)',
        [diveId, jsonEncode([for (final s in samples) s.gasIndex])]);
  }

  /// Persisted RMV (l/min) of a dive (own column `PandiveSac`), or null.
  double? diveRmv(int logId) => _num(_logbookValue(logId, 'PandiveSac'));

  /// Computes the RMV and stores it in our own column `Logbook.PandiveSac`.
  void recomputeRmv(int logId) {
    final d = getDive(logId);
    if (d == null) return;
    final rmv = computeRmv(diveTanks(logId),
        divetimeMin: d.durationMin, avgDepthM: d.avgDepth);
    // Only if it changes: an UPDATE that leaves the same value (e.g. NULL -> NULL
    // when data is missing) also fires the write-stamp trigger,
    // and since it ran on every open, sync saw "modified on both sides".
    _db.execute(
        'UPDATE Logbook SET PandiveSac = ? WHERE ID = ? AND PandiveSac IS NOT ?',
        [rmv, logId, rmv]);
  }

  /// Fills `PandiveSac` where missing and there are cylinders with pressures (on open).
  void _fillMissingRmv() {
    final rows = _db.select(
      'SELECT L.ID FROM Logbook L WHERE ${_live('L')} '
      'AND L.PandiveSac IS NULL AND EXISTS (SELECT 1 FROM Tank T '
      'WHERE T.LogID = L.ID AND T.PresS IS NOT NULL AND T.PresE IS NOT NULL '
      'AND T.Tanksize IS NOT NULL)',
    );
    for (final r in rows) {
      recomputeRmv(r['ID'] as int);
    }
  }

  // --- "my cylinders" presets ---

  List<TankPreset> listTankPresets() {
    final rows = _db.select(
      'SELECT Id, Name, Litres, Material FROM PandiveTankPreset '
      'ORDER BY Litres, Name',
    );
    return rows
        .map((r) => TankPreset(
              id: r['Id'] as int,
              name: _str(r['Name']) ?? '',
              litres: _num(r['Litres']) ?? 0,
              material: _materialFromInt(r['Material'] as int?) ??
                  TankMaterial.aluminium,
            ))
        .toList()
      ..sort((a, b) {
        final c = a.litres.compareTo(b.litres);
        return c != 0 ? c : compareFold(a.name, b.name);
      });
  }

  int createTankPreset(String name, double litres, TankMaterial material) {
    _db.execute(
      'INSERT INTO PandiveTankPreset (Name, Litres, Material) VALUES (?,?,?)',
      [name.trim(), litres, _materialToInt(material)],
    );
    return _db.lastInsertRowId;
  }

  void updateTankPreset(
      int id, String name, double litres, TankMaterial material) {
    _db.execute(
      'UPDATE PandiveTankPreset SET Name=?, Litres=?, Material=? WHERE Id=?',
      [name.trim(), litres, _materialToInt(material), id],
    );
  }

  void deleteTankPreset(int id) =>
      _db.execute('DELETE FROM PandiveTankPreset WHERE Id = ?', [id]);
}

/// A cylinder row that says nothing: no size, no pressures, air or unset mix.
bool _isBlankTank(Row t) {
  bool unset(Object? v) => v == null || (v is num && v == 0);
  final o2 = t['O2'];
  return unset(t['Tanksize']) &&
      unset(t['PresS']) &&
      unset(t['PresE']) &&
      (unset(o2) || (o2 is num && o2 == 21)) &&
      unset(t['He']);
}
