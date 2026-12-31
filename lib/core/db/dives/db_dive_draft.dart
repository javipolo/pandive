part of '../divemate_db.dart';

/// Saving what the dive editor produces ([DiveDraft]). All or nothing.
extension DivemateDbDiveDraft on DivemateDb {
  /// Creates a dive from [d] ([number] defaults to the next one) and returns
  /// its ID.
  int createDive(DiveDraft d, {int? number}) => inTransaction(() {
        final id = _insertDive(d.when, _draftColumns(d), number: number);
        setDivePort(id, d.port?.id);
        setDiveTags(id, [for (final t in d.tags) t.id]);
        setDiveTanks(id, d.tanks);
        return id;
      });

  /// Saves in dive [id] what changed from [before] to [after]. The rest isn't
  /// rewritten: the editor can't show all a dive holds (a place or buddies
  /// only as text, seconds, decimals, DiveMate's own cylinder columns).
  void updateDiveFromDraft(int id, DiveDraft before, DiveDraft after) =>
      inTransaction(() {
        final old = _draftColumns(before), now = _draftColumns(after);
        final changed = {
          for (final e in now.entries)
            if (e.value != old[e.key]) e.key: e.value,
        };
        // Always together: a place without its ID, or half a date, is wrong.
        for (final group in const [
          ['Divedate', 'Entrytime'],
          ['Place', 'Country', 'PlaceID'],
          ['Buddy', 'BuddyIDs'],
        ]) {
          if (!group.any(changed.containsKey)) continue;
          for (final c in group) {
            changed[c] = now[c];
          }
        }
        updateDive(id, changed); // nothing if empty
        if (after.port?.id != before.port?.id) setDivePort(id, after.port?.id);
        if (!identical(after.tags, before.tags)) setDiveTags(id, [for (final t in after.tags) t.id]);
        if (!identical(after.tanks, before.tanks)) {
          setDiveTanks(id, after.tanks);
        } else {
          recomputeRmv(id); // depends on the time and depth too
        }
      });

  Map<String, Object?> _draftColumns(DiveDraft d) => {
        'Divedate': _sqlDate(d.when),
        'Entrytime': _sqlTime(d.when),
        'Depth': d.maxDepth,
        'DepthAvg': d.avgDepth,
        'Divetime': d.durationMin,
        'Watertemp': d.waterTemp,
        'Airtemp': d.airTemp,
        ..._gearColumns(d.gear),
        'PandiveGearAuto': d.gearRepeated ? 1 : null,
        'Surfint': d.surfaceInterval,
        'Comments': d.comments,
        'Rating': d.rating,
        'Divetype': d.diveType,
        'Place': d.site?.name,
        'Country': d.site?.country,
        'PlaceID': d.site?.id,
        'Buddy':
            d.buddies.isEmpty ? null : d.buddies.map((b) => b.name).join(', '),
        'BuddyIDs':
            d.buddies.isEmpty ? null : d.buddies.map((b) => b.id).join(','),
      };
}
