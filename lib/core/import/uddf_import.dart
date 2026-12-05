/// Imports dives from UDDF (Universal Dive Data Format, 3.x), as exported by
/// Subsurface, Shearwater, Suunto DM5, MacDive… Reached through
/// `importSubsurfaceXml`, which hands over documents whose root is `<uddf>`.
/// UDDF uses SI units: depth m, time s, temperature K, pressure Pa, volume m³.
/// Parsed dive by dive (`xml_dive_chunks.dart`): files can be tens of MB.
library;

import 'dart:math' show max;

import 'package:xml/xml.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/xml_dive_chunks.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/surface_interval.dart';

XmlElement? _el(XmlElement? e, String name) => e?.getElement(name);
String? _text(XmlElement? e, String name) {
  final s = _el(e, name)?.innerText.trim();
  return (s == null || s.isEmpty) ? null : s;
}
double? _num(XmlElement? e, String name) =>
    double.tryParse(_text(e, name) ?? '');

/// Kelvin -> °C (UDDF is K; tolerate files that already wrote °C).
double? _celsius(double? k) => k == null ? null : (k > 150 ? k - 273.15 : k);

/// The ids an element links to (`<link ref="…"/>`), trimmed: Subsurface
/// writes ids as `%8x`, padded with spaces.
Iterable<String> _links(XmlElement? e) => [
      for (final l in e?.findElements('link') ?? const <XmlElement>[])
        if ((l.getAttribute('ref') ?? '').trim().isNotEmpty)
          l.getAttribute('ref')!.trim(),
    ];

/// A tank volume in litres. UDDF says m³ (0.012), but Subsurface writes
/// litres / 10⁶ (0.000012) and some tools write litres (12): take the
/// reading that gives a plausible cylinder.
double? _litres(double? v) {
  if (v == null || v <= 0) return null;
  for (final l in [v * 1000, v * 1e6, v]) {
    if (l >= 0.5 && l <= 50) return l;
  }
  return null;
}

typedef _Site = ({String? name, String? country, double? lat, double? lon});

class _Refs {
  final sites = <String, _Site>{};
  final buddies = <String, String>{};
  final mixes = <String, ({double? o2, double? he})>{};
  final computers = <String, String>{};

  _Refs(List<XmlDocument> docs) {
    Iterable<XmlElement> all(String tag) =>
        docs.expand((d) => d.findAllElements(tag));
    for (final s in all('site')) {
      final id = s.getAttribute('id')?.trim();
      if (id == null) continue;
      final geo = _el(s, 'geography');
      sites[id] = (
        name: _text(s, 'name') ?? _text(geo, 'location'),
        country: _text(_el(geo, 'address'), 'country'),
        lat: _num(geo, 'latitude'),
        lon: _num(geo, 'longitude'),
      );
    }
    for (final b in all('buddy')) {
      final id = b.getAttribute('id')?.trim();
      final p = _el(b, 'personal');
      final name = [_text(p, 'firstname'), _text(p, 'lastname')]
          .whereType<String>()
          .join(' ');
      if (id != null && name.isNotEmpty) buddies[id] = name;
    }
    for (final m in all('mix')) {
      final id = m.getAttribute('id')?.trim();
      if (id != null) mixes[id] = (o2: _num(m, 'o2'), he: _num(m, 'he'));
    }
    for (final c in all('divecomputer')) {
      final id = c.getAttribute('id')?.trim();
      final name = _text(c, 'model') ?? _text(c, 'name');
      if (id != null && name != null) computers[id] = name;
    }
  }
}

/// Imports the dives of a UDDF document. Returns how many were added.
Future<int> importUddf(DivemateDb db, String xml,
    {void Function(int done, int total)? onProgress}) {
  final refs = _Refs([
    for (final tag in ['diver', 'divesite', 'gasdefinitions'])
      ?xmlSection(xml, tag),
  ]);
  return importXmlDives(db, xml, (d) => _importOne(db, d, refs),
      onProgress: onProgress);
}

/// Whether [xml] is UDDF (its root element, near the start, is `<uddf`).
bool isUddf(String xml) =>
    xml.substring(0, xml.length.clamp(0, 2048)).contains('<uddf');

bool _importOne(DivemateDb db, XmlElement dive, _Refs refs) {
  final before = _el(dive, 'informationbeforedive');
  final after = _el(dive, 'informationafterdive');
  final dt = DateTime.tryParse(_text(before, 'datetime') ?? '');
  if (dt == null) return false;

  final links = [..._links(before), ..._links(_el(before, 'equipmentused'))];
  final site = links.map((r) => refs.sites[r]).whereType<_Site>().firstOrNull;
  final buddies = links.map((r) => refs.buddies[r]).whereType<String>().toList();
  final computer = links.map((r) => refs.computers[r]).whereType<String>().firstOrNull;

  // Subsurface writes one <tankdata> per cylinder slot even when empty: keep
  // the ones with data, or a single one carrying the mix if none has any.
  final tanks = [
    for (final t in dive.findElements('tankdata'))
      () {
        final mix = _links(t).map((r) => refs.mixes[r]).nonNulls.firstOrNull;
        final vol = _num(t, 'tankvolume');
        final begin = _num(t, 'tankpressurebegin');
        final end = _num(t, 'tankpressureend');
        return Cylinder(
          size: _litres(vol),
          o2: mix?.o2 == null ? null : mix!.o2! * 100,
          he: mix?.he == null ? null : mix!.he! * 100,
          pressureStart: begin == null ? null : begin / 1e5,
          pressureEnd: end == null ? null : end / 1e5,
        );
      }(),
  ];
  final withData = [
    for (final c in tanks)
      if (c.size != null || c.pressureStart != null || c.pressureEnd != null) c
  ];
  final cylinders = withData.isNotEmpty ? withData : tanks.take(1).toList();

  // Waypoints only carry the temperature when it changes: carry it over.
  double? temp;
  final samples = [
    for (final w in _el(dive, 'samples')?.findElements('waypoint') ??
        const <XmlElement>[])
      DiveSample(
        ((_num(w, 'divetime') ?? 0) * 1000).round(),
        _num(w, 'depth') ?? 0,
        temp = _celsius(_num(w, 'temperature')) ?? temp,
      ),
  ];
  final notes = (_el(after, 'notes')?.findElements('para') ?? const [])
      .map((p) => p.innerText.trim())
      // Subsurface opens its notes with a bare "Summary:" heading.
      .where((p) => p.isNotEmpty && p != 'Summary:')
      .join('\n');
  // Surface interval: <passedtime> in seconds (<infinity/> = first dive).
  final surfSecs =
      _num(_el(before, 'surfaceintervalbeforedive'), 'passedtime');
  final secs = _num(after, 'diveduration') ??
      (samples.isEmpty ? null : samples.last.timeMs / 1000);

  return db.importExternalDive(
    dateTime: dt,
    placeName: site?.name,
    country: site?.country,
    lat: site?.lat,
    lon: site?.lon,
    comments: notes.isEmpty ? null : notes,
    buddies: buddies,
    maxDepth: _num(after, 'greatestdepth') ??
        (samples.isEmpty ? null : samples.map((s) => s.depth).reduce(max)),
    avgDepth: _num(after, 'averagedepth'),
    durationMin: secs == null ? null : secs / 60,
    waterTemp: _celsius(_num(after, 'lowesttemperature')),
    airTemp: _celsius(_num(before, 'airtemperature')),
    computer: computer,
    o2: cylinders.isNotEmpty ? cylinders.first.o2 : null,
    samples: samples,
    cylinders: cylinders,
    surfaceInterval: (surfSecs == null || surfSecs <= 0)
        ? null
        : formatSurfint(surfSecs ~/ 60),
  );
}
