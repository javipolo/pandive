part of '../divemate_db.dart';

/// Import of external dives (e.g. Subsurface) with profile, cylinders,
/// site, buddies and tags.
extension DivemateDbImportExt on DivemateDb {
  /// Inserts a dive from another program. Dedupe by date/time (ignores those
  /// already present, except deleted ones). Returns true if it inserted it.
  /// Without a surface interval of its own it stays empty (Tools → Fill surface
  /// intervals).
  bool importExternalDive(ExternalDive d) => inTransaction(() {
        if (hasDiveAt(d.when)) return false;
        final (interval, prof, prof2) = _encodeProfile(d.samples);
        final temps = [for (final s in d.samples) ?s.temp];
        final place = d.place?.trim() ?? '';
        final buddies = _nonBlank(d.buddies);

        final id = _insertDive(d.when, {
          'PlaceID': place.isEmpty
              ? null
              : findOrCreateSite(place, country: d.country, lat: d.lat, lon: d.lon),
          'Place': d.place,
          'Country': d.country,
          'Depth': d.maxDepth,
          'DepthAvg': d.avgDepth ?? _avgSampleDepth(d.samples),
          'Divetime': d.durationMin,
          'Watertemp': d.waterTemp ?? _min(temps),
          'PandiveAvgTemp': _avg(temps),
          'Airtemp': d.airTemp,
          'Computer': d.computer,
          'O2': d.cylinders.firstOrNull?.o2,
          'ProfileInt': interval,
          'Profile': prof,
          'Profile2': prof2,
          'Comments': d.comments,
          'Buddy': buddies.isEmpty ? null : buddies.join(', '),
          'BuddyIDs':
              buddies.isEmpty ? null : buddies.map(findOrCreateBuddy).join(','),
          'Surfint': d.surfaceInterval,
        });
        if (d.cylinders.isNotEmpty) setDiveTanks(id, d.cylinders);
        final tagIds = [for (final n in _nonBlank(d.tags)) findOrCreateTag(n)];
        if (tagIds.isNotEmpty) setDiveTags(id, tagIds);
        return true;
      });

  List<String> _nonBlank(List<String> names) =>
      [for (final n in names) if (n.trim().isNotEmpty) n.trim()];

  /// Fills an existing dive with the data of an imported one (e.g. the SSI
  /// CSV) without touching what it already has: site, country, depth,
  /// duration and computer only if empty; buddies and tags are added to the
  /// existing ones. Profile, cylinders and everything else are kept.
  /// Returns true if anything changed.
  bool fillDiveFromImport(int id, ExternalDive d) => inTransaction(() {
        final rows = _db.select(
          'SELECT Place, PlaceID, Country, Depth, Divetime, Computer '
          'FROM Logbook WHERE ID=?',
          [id],
        );
        if (rows.isEmpty) return false;
        final r = rows.first;
        bool blank(Object? v) => v == null || (v is String && v.trim().isEmpty);
        bool zero(Object? v) => v == null || (v is num && v <= 0);
        final place = d.place?.trim();
        final fields = <String, Object?>{};
        if (place != null &&
            place.isNotEmpty &&
            blank(r['Place']) &&
            r['PlaceID'] == null) {
          fields['Place'] = place;
          fields['PlaceID'] = findOrCreateSite(place, country: d.country);
        }
        if (!blank(d.country) && blank(r['Country'])) {
          fields['Country'] = d.country;
        }
        if (d.maxDepth != null && zero(r['Depth'])) fields['Depth'] = d.maxDepth;
        if (d.durationMin != null && zero(r['Divetime'])) {
          fields['Divetime'] = d.durationMin;
        }
        if (!blank(d.computer) && blank(r['Computer'])) {
          fields['Computer'] = d.computer;
        }
        var changed = fields.isNotEmpty;
        if (changed) updateDive(id, fields);
        final have = {for (final b in diveBuddies(id)) b.name.toLowerCase()};
        final newBuddies = [
          for (final n in _nonBlank(d.buddies))
            if (!have.contains(n.toLowerCase())) n,
        ];
        if (newBuddies.isNotEmpty) {
          addDiveBuddies(id, newBuddies);
          changed = true;
        }
        for (final n in _nonBlank(d.tags)) {
          if (addTagToDives(findOrCreateTag(n), [id]) > 0) changed = true;
        }
        return changed;
      });
}
