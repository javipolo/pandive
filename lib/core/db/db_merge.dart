part of 'divemate_db.dart';

/// Thrown if the surface interval between two dives exceeds the maximum.
class MergeTooFarException implements Exception {
  final int gapMinutes;
  MergeTooFarException(this.gapMinutes);
}

extension DivemateDbMerge on DivemateDb {
  /// Merges [ids] into one (the oldest keeps number/date/site) and returns its
  /// ID. Adds up the times, max depth = the largest, concatenated profile (with
  /// the surface gap), buddies/tags/cylinders = union. The others are deleted.
  /// All or nothing. Throws [MergeTooFarException] if any gap exceeds
  /// [maxGapMin] and [ArgumentError] with fewer than two dives.
  int mergeDives(List<int> ids, {required int maxGapMin}) {
    final dives = ids.map(getDive).whereType<Dive>().toList()
      ..sort((a, b) =>
          (a.date ?? DateTime(0)).compareTo(b.date ?? DateTime(0)));
    if (dives.length < 2) {
      throw ArgumentError.value(ids, 'ids', 'needs at least two dives');
    }
    _checkMergeGaps(dives, maxGapMin);
    return inTransaction(() {
      final id = dives.first.id;
      _mergeProfiles(id, dives); // reads the cylinders of each: goes first
      _mergeTotals(id, dives);
      _mergeBuddyNames(id, dives);
      setDiveTags(id, {
        for (final d in dives)
          for (final t in tagsForDive(d.id)) t.id: t,
      }.values.toList());
      setDiveTanks(id, [for (final d in dives) ...cylinders(d.id)]);
      deleteDives([for (final d in dives.skip(1)) d.id]);
      return id;
    });
  }

  void _checkMergeGaps(List<Dive> dives, int maxGapMin) {
    for (var i = 1; i < dives.length; i++) {
      final prev = dives[i - 1], cur = dives[i];
      if (prev.date == null || cur.date == null || prev.durationMin == null) {
        continue;
      }
      final prevEnd =
          prev.date!.add(Duration(minutes: prev.durationMin!.round()));
      final gap = cur.date!.difference(prevEnd).inMinutes;
      if (gap > maxGapMin) throw MergeTooFarException(gap);
    }
  }

  /// Time, depths and water temperature of the whole. The averages come from
  /// the profile if every part has one; otherwise from what each dive says.
  void _mergeTotals(int id, List<Dive> dives) {
    final merged = diveProfile(id);
    final complete =
        merged != null && dives.every((d) => diveProfile(d.id) != null);
    var weight = 0.0, sum = 0.0;
    for (final d in dives) {
      if (d.avgDepth == null) continue;
      final w = (d.durationMin ?? 0) > 0 ? d.durationMin! : 1.0;
      weight += w;
      sum += w * d.avgDepth!;
    }
    final temps = merged?.temps.whereType<double>() ?? const <double>[];
    _db.execute(
      'UPDATE Logbook SET Divetime=?, Depth=?, DepthAvg=?, Watertemp=?, '
      'PandiveAvgTemp=?, Updated=? WHERE ID=?',
      [
        dives.fold<double>(0, (s, d) => s + (d.durationMin ?? 0)),
        dives.map((d) => d.maxDepth).whereType<double>().fold<double?>(
            null, (m, v) => m == null || v > m ? v : m),
        complete
            ? _avg(merged.depths.where((d) => d > 0))
            : (weight > 0 ? sum / weight : null),
        _min([...dives.map((d) => d.waterTemp).whereType<double>(), ...temps]),
        _avg(temps),
        _nowStamp(),
        id,
      ],
    );
  }

  /// Union of the buddies; those only written as text stay as text.
  void _mergeBuddyNames(int id, List<Dive> dives) {
    final linked = {
      for (final d in dives)
        for (final b in diveBuddies(d.id)) b.id: b.name,
    };
    final names = {for (final n in linked.values) n.toLowerCase(): n};
    for (final d in dives) {
      for (final n in (d.buddy ?? '').split(',')) {
        final name = n.trim();
        if (name.isNotEmpty) names.putIfAbsent(name.toLowerCase(), () => name);
      }
    }
    if (names.isEmpty) return;
    updateDive(id, {
      'Buddy': names.values.join(', '),
      'BuddyIDs': linked.isEmpty ? null : linked.keys.join(','),
    });
  }

  /// Stores in dive [id] the profiles of [dives] one after another.
  void _mergeProfiles(int id, List<Dive> dives) {
    final samples = _stitchProfiles(dives);
    if (samples.length < 2) return; // no profiles: nothing to store
    final (interval, prof, prof2) = _encodeProfile(samples);
    final prof4 = _encodeProfile4(samples);
    _db.execute(
      'UPDATE Logbook SET ProfileInt=?, Profile=?, Profile2=?, Profile4=?, '
      'Deco=? WHERE ID=?',
      [
        interval, prof, prof2, prof4,
        // 1 if any of them had deco; null if none says.
        [for (final d in dives) ?d.deco, ?_decoFlag(prof4)]
            .fold<int?>(null, (a, b) => max(a ?? 0, b)),
        id,
      ],
    );
    _storeGasPerSample(id, samples);
    storeSampleExtra(id, samples);
  }

  /// The profiles of [dives] on one time scale (the finest of theirs), with the
  /// gaps between them as surface (0 m). Each dive's gas indices are shifted by
  /// the cylinders of the previous ones.
  List<DiveSample> _stitchProfiles(List<Dive> dives) {
    final profiles = {for (final d in dives) d.id: ?diveProfile(d.id)};
    if (profiles.isEmpty) return const [];
    final interval =
        profiles.values.map((p) => p.intervalSeconds).reduce(min);
    final start = dives.first.date;
    final out = <DiveSample>[];
    int nextMs() => out.length * interval * 1000;
    var tanksBefore = 0;
    for (final d in dives) {
      final p = profiles[d.id];
      if (p != null) {
        if (start != null && d.date != null) {
          final from = d.date!.difference(start).inSeconds / interval;
          while (out.length < from.round()) {
            out.add(DiveSample(nextMs(), 0, null));
          }
        }
        final gas = gasPerSample(d.id);
        final steps = (p.depths.length - 1) * p.intervalSeconds ~/ interval;
        for (var k = 0; k <= steps; k++) {
          final i = k * interval ~/ p.intervalSeconds;
          final g = gas != null && i < gas.length ? gas[i] : null;
          out.add(DiveSample(nextMs(), p.depths[i], p.temps[i],
              ndl: p.ndl[i],
              tts: p.tts[i],
              ceiling: p.ceiling[i],
              gasIndex: g == null ? null : g + tanksBefore,
              ppo2: p.ppo2[i],
              cns: p.cns[i],
              pressure: p.pressure[i],
              rbt: p.rbt[i]));
        }
      }
      tanksBefore += cylinders(d.id).length;
    }
    return out;
  }
}
