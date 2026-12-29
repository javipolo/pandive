/// Imports a big dive-log XML (Subsurface, UDDF) dive by dive instead of
/// parsing it into one DOM: a 77 MB UDDF with 1000+ dives needed ~2 GB as a
/// single document, enough for Android to kill the app. The reference
/// sections (sites, buddies, mixes) are parsed on their own with
/// [xmlSection]; the dives are cut out as text and parsed in small batches
/// off the main isolate, so the progress bar moves from the start.
library;

import 'dart:isolate';

import 'package:xml/xml.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';

/// Start/end offsets of each `<tag …>…</tag>` (or `<tag …/>`) in [xml].
/// Not for tags that nest inside themselves (`dive`, `site` and the like
/// don't). `<dive` doesn't match `<divecomputer`, `<dives>` or `<diver>`.
List<(int, int)> xmlElementRanges(String xml, String tag) {
  final open = RegExp('<$tag[\\s>/]');
  final close = '</$tag>';
  final ranges = <(int, int)>[];
  var from = 0;
  while (true) {
    final m = open.allMatches(xml, from).firstOrNull;
    if (m == null) break;
    final gt = xml.indexOf('>', m.start);
    if (gt < 0) break;
    int end;
    if (xml.codeUnitAt(gt - 1) == 0x2F /* / */) {
      end = gt + 1;
    } else {
      final c = xml.indexOf(close, gt);
      if (c < 0) break;
      end = c + close.length;
    }
    ranges.add((m.start, end));
    from = end;
  }
  return ranges;
}

/// The first `<tag>…</tag>` of [xml], parsed; null if there is none.
XmlDocument? xmlSection(String xml, String tag) {
  final r = xmlElementRanges(xml, tag).firstOrNull;
  return r == null ? null : XmlDocument.parse(xml.substring(r.$1, r.$2));
}

// Top level, so the isolate's closure captures only [parts] (a closure
// inside importXmlDives would drag the DB along, which can't be sent).
Future<List<XmlElement>> _parseOffThread(List<String> parts) => Isolate.run(
    () => [for (final p in parts) XmlDocument.parse(p).rootElement]);

/// Imports what [read] gets out of every `<dive>` of [xml], in batches: each parsed off
/// the main isolate and written in one transaction, yielding in between.
/// Returns how many were added (not those already there), renumbering if any.
Future<int> importXmlDives(
  DivemateDb db,
  String xml,
  ExternalDive? Function(XmlElement dive) read, {
  void Function(int done, int total)? onProgress,
}) async {
  final ranges = xmlElementRanges(xml, 'dive');
  var added = 0;
  const batch = 20;
  for (var i = 0; i < ranges.length; i += batch) {
    final part = ranges.sublist(i, (i + batch).clamp(0, ranges.length));
    final texts = [for (final (s, e) in part) xml.substring(s, e)];
    final dives = await _parseOffThread(texts);
    added += db.inTransaction(() => dives.map(read).nonNulls.where(db.importExternalDive).length);
    onProgress?.call(i + part.length, ranges.length);
    await Future<void>.delayed(Duration.zero);
  }
  if (added > 0) db.autoRenumber();
  return added;
}
