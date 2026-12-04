/// Imports dives from Subsurface XML (.ssrf) into the logbook. Inverse of
/// `subsurface_export.dart`. Returns how many new dives were added. A UDDF
/// document (root `<uddf>`) is handed to `uddf_import.dart`, so every XML
/// import path (Tools, open with, share) takes both.
library;

import 'dart:isolate';
import 'dart:math' show max;

import 'package:xml/xml.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/uddf_import.dart';
import 'package:pandive/core/models/models.dart';

/// First number of a value with a unit: "12.3 m" -> 12.3, "32.0%" -> 32.0.
double? _num(String? s) {
  if (s == null) return null;
  final m = RegExp(r'-?\d+(\.\d+)?').firstMatch(s);
  return m == null ? null : double.tryParse(m.group(0)!);
}

XmlElement? _first(Iterable<XmlElement> e) => e.isEmpty ? null : e.first;

/// "mm:ss" (or "h:mm:ss") -> seconds.
int _secs(String? s) {
  if (s == null) return 0;
  final parts = s.trim().split(' ').first.split(':');
  var sec = 0;
  for (final p in parts) {
    sec = sec * 60 + (int.tryParse(p) ?? 0);
  }
  return sec;
}

// Parses the XML (MBs with thousands of samples) in another isolate so as not
// to block the UI. Separate function: the closure must only capture [xml] (if
// it captured the DB, it couldn't be sent to the isolate).
Future<XmlDocument> _parseOffThread(String xml) =>
    Isolate.run(() => XmlDocument.parse(xml));

typedef _Site = ({String name, String? country, double? lat, double? lon});

/// "lat lon" -> (lat, lon), or nulls.
(double?, double?) _gps(String? s) {
  final g = s?.trim().split(RegExp(r'\s+'));
  if (g == null || g.length != 2) return (null, null);
  return (double.tryParse(g[0]), double.tryParse(g[1]));
}

/// The `<divesites>` table by uuid. Subsurface writes the name as a `name`
/// attribute (old files, and ours) or as a `<name>` child element (current
/// Subsurface), and the country as `<geo cat='2'>` (taxonomy "country").
/// Uuids are `%8x`, so they may carry leading spaces: keys are trimmed.
Map<String, _Site> _readSites(XmlDocument doc) {
  final sites = <String, _Site>{};
  for (final s in doc.findAllElements('site')) {
    final uuid = s.getAttribute('uuid')?.trim();
    if (uuid == null || uuid.isEmpty) continue;
    final name = s.getAttribute('name') ??
        _first(s.findElements('name'))?.innerText ??
        '';
    final country = _first(s
            .findElements('geo')
            .where((g) => g.getAttribute('cat')?.trim() == '2'))
        ?.findElements('value')
        .map((v) => v.innerText.trim())
        .firstOrNull;
    final (lat, lon) = _gps(s.getAttribute('gps'));
    sites[uuid] = (
      name: name.trim(),
      country: (country == null || country.isEmpty) ? null : country,
      lat: lat,
      lon: lon,
    );
  }
  return sites;
}

/// The dive's site: from `divesiteid`, or the old (pre-divesites) format's
/// `<location gps='…'>Name</location>` inside the dive.
_Site? _diveSite(XmlElement dive, Map<String, _Site> sites) {
  final byId = sites[dive.getAttribute('divesiteid')?.trim()];
  if (byId != null) return byId;
  final loc = _first(dive.findElements('location'));
  if (loc == null) return null;
  final (lat, lon) = _gps(loc.getAttribute('gps'));
  return (name: loc.innerText.trim(), country: null, lat: lat, lon: lon);
}

Future<int> importSubsurfaceXml(DivemateDb db, String xml,
    {void Function(int done, int total)? onProgress}) async {
  final doc = await _parseOffThread(xml);
  if (doc.rootElement.name.local == 'uddf') {
    return importUddfDoc(db, doc, onProgress: onProgress);
  }
  final sites = _readSites(doc);

  final dives = doc.findAllElements('dive').toList();
  var added = 0;
  // In chunks: one transaction each (much faster than one commit per
  // statement) and yield the thread between chunks so the bar advances and
  // Android doesn't show "app not responding".
  const chunk = 20;
  for (var i = 0; i < dives.length; i += chunk) {
    final part = dives.sublist(i, (i + chunk).clamp(0, dives.length));
    added += db.inTransaction(
        () => part.where((d) => _importOne(db, d, sites)).length);
    onProgress?.call(i + part.length, dives.length);
    await Future<void>.delayed(Duration.zero);
  }
  if (added > 0) db.autoRenumber();
  return added;
}

bool _importOne(DivemateDb db, XmlElement dive, Map<String, _Site> sites) {
  final date = dive.getAttribute('date');
  final time = dive.getAttribute('time') ?? '00:00:00';
  if (date == null) return false;
  final dt = DateTime.tryParse('${date}T$time');
  if (dt == null) return false;

  final site = _diveSite(dive, sites);
  final dur = dive.getAttribute('duration');
  final tags = (dive.getAttribute('tags') ?? '')
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  final buddies = dive
      .findElements('buddy')
      .expand((b) => b.innerText.split(','))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  final notes = dive.findElements('notes').map((e) => e.innerText).join('\n');

  final cylinders = [
    for (final c in dive.findElements('cylinder'))
      Cylinder(
        size: _num(c.getAttribute('size')),
        o2: _num(c.getAttribute('o2')),
        he: _num(c.getAttribute('he')),
        pressureStart: _num(c.getAttribute('start')),
        pressureEnd: _num(c.getAttribute('end')),
      ),
  ];

  final dc = _first(dive.findElements('divecomputer'));
  // Subsurface only writes a sample's temp when it changes: carry it over.
  double? temp;
  final samples = [
    for (final s in dc?.findElements('sample') ?? const <XmlElement>[])
      DiveSample(_secs(s.getAttribute('time')) * 1000,
          _num(s.getAttribute('depth')) ?? 0,
          temp = _num(s.getAttribute('temp')) ?? temp),
  ];
  // `<depth>`/`<temperature>` go in the divecomputer; Subsurface also writes
  // them in the dive itself when they differ (edited by hand): those win.
  XmlElement? diveOrDc(String tag) =>
      _first(dive.findElements(tag)) ??
      _first(dc?.findElements(tag) ?? const <XmlElement>[]);
  final depth = diveOrDc('depth');
  final temps = diveOrDc('temperature');
  final maxDepth = _num(depth?.getAttribute('max')) ??
      (samples.isEmpty ? null : samples.map((s) => s.depth).reduce(max));

  return db.importExternalDive(
    dateTime: dt,
    placeName: site?.name,
    country: site?.country,
    lat: site?.lat,
    lon: site?.lon,
    comments: notes.isEmpty ? null : notes,
    buddies: buddies,
    tagNames: tags,
    maxDepth: maxDepth,
    avgDepth: _num(depth?.getAttribute('mean')),
    durationMin: dur == null ? null : _secs(dur) / 60.0,
    waterTemp: _num(temps?.getAttribute('water')),
    airTemp: _num(temps?.getAttribute('air')),
    computer: dc?.getAttribute('model'),
    o2: cylinders.isNotEmpty ? cylinders.first.o2 : null,
    samples: samples,
    cylinders: cylinders,
  );
}
