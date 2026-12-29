/// Site import plan from a JSON: computes which sites to add and
/// which to modify (filling/overwriting with the JSON's non-null fields; the
/// null ones touch nothing). Match by name (accent-insensitive), preferring country if given.
library;

import 'dart:convert';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/text/collate.dart';

enum SiteImportAction { add, modify }

class SiteImport {
  final String name;
  final SiteImportAction action;
  final int? existingId; // site to modify (null if add)
  final SiteDraft site; // the site as it will be left
  final List<SiteField> changed; // what the file adds or changes, for display
  const SiteImport(
      {required this.name,
      required this.action,
      this.existingId,
      required this.site,
      required this.changed});
}

enum SiteField { country, region, latitude, longitude }

String _norm(String? s) => foldAccents((s ?? '').trim().toLowerCase());
bool _sameNum(double? a, double? b) =>
    a != null && b != null && (a - b).abs() < 1e-6;

/// Computes the plan without touching the DB. Skips sites that don't change.
List<SiteImport> planSiteImport(DivemateDb db, String jsonStr) {
  final data = jsonDecode(jsonStr);
  if (data is! List) return const [];
  final sites = db.listSites();
  final out = <SiteImport>[];

  for (final e in data) {
    if (e is! Map) continue;
    final name = (e['name'] as String?)?.trim();
    if (name == null || name.isEmpty) continue;
    final region = (e['region'] as String?)?.trim();
    final country = (e['country'] as String?)?.trim();
    final coords = e['coordinates'];
    final lat = coords is Map ? (coords['latitude'] as num?)?.toDouble() : null;
    final lon = coords is Map ? (coords['longitude'] as num?)?.toDouble() : null;

    final matches = sites.where((s) => _norm(s.name) == _norm(name)).toList();
    DiveSite? target;
    if (matches.isNotEmpty) {
      target = country != null
          ? matches.firstWhere((s) => _norm(s.country) == _norm(country),
              orElse: () => matches.first)
          : matches.first;
    }

    // Only what the file has and differs from the site as it is.
    String? newText(String? v, String? old) =>
        v == null || v.isEmpty || _norm(v) == _norm(old) ? null : v;
    double? newCoord(double? v, double? old) => v == null || _sameNum(v, old)
        ? null
        : double.parse(v.toStringAsFixed(6));
    final newCountry = newText(country, target?.country);
    final newRegion = newText(region, target?.region);
    final newLat = newCoord(lat, target?.lat);
    final newLon = newCoord(lon, target?.lon);
    final changed = [
      if (newCountry != null) SiteField.country,
      if (newRegion != null) SiteField.region,
      if (newLat != null) SiteField.latitude,
      if (newLon != null) SiteField.longitude,
    ];
    if (target != null && changed.isEmpty) continue;
    out.add(SiteImport(
        name: name,
        action: target == null ? SiteImportAction.add : SiteImportAction.modify,
        existingId: target?.id,
        site: (target == null ? SiteDraft(name: name) : SiteDraft.of(target))
            .copyWith(
                country: newCountry,
                region: newRegion,
                lat: newLat,
                lon: newLon),
        changed: changed));
  }
  return out;
}

/// Applies the [selected] ones to the DB. Returns how many were added/modified.
int applySiteImport(DivemateDb db, Iterable<SiteImport> selected) =>
    db.inTransaction(() {
      var n = 0;
      for (final si in selected) {
        if (si.action == SiteImportAction.add) {
          db.createSite(si.site);
        } else if (si.existingId != null) {
          db.updateSite(si.existingId!, si.site);
        }
        n++;
      }
      return n;
    });
