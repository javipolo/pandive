/// Imports a big dive-log XML (Subsurface, UDDF) dive by dive instead of
/// parsing it into one DOM: a 77 MB UDDF with 1000+ dives needed ~2 GB as a
/// single document, enough for Android to kill the app. The reference
/// sections (sites, buddies, mixes) are parsed on their own with
/// [xmlSection]; the dives are cut out as text and parsed in small batches
/// off the main isolate (except on web, which has none), so the progress bar
/// moves from the start.
library;

import 'package:flutter/foundation.dart' show compute;
import 'package:xml/xml.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/dive_import_row.dart';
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

/// Reads one `<dive>`; null if it has no usable date. Runs in another isolate:
/// build it in a top-level function, so it only captures what it needs.
typedef XmlDiveReader = ExternalDive? Function(XmlElement dive);

List<ExternalDive?> _read(List<String> texts, XmlDiveReader read) =>
    [for (final x in texts) _readOne(x, read)];

// One broken dive counts as unreadable; the rest are still imported.
ExternalDive? _readOne(String text, XmlDiveReader read) {
  try {
    return read(XmlDocument.parse(text).rootElement);
  } on XmlException {
    return null;
  }
}

// Top level for the same reason: the DB can't be sent to an isolate.
Future<List<ExternalDive?>> _readOffThread(
        List<String> texts, XmlDiveReader read) =>
    compute((_) => _read(texts, read), null);

/// The same without what the review doesn't show: with the profiles, a big
/// file wouldn't fit in memory.
Future<List<ExternalDive?>> _summariseOffThread(
        List<String> texts, XmlDiveReader read) =>
    compute(
        (_) => [
              for (final d in _read(texts, read))
                d == null
                    ? null
                    : ExternalDive(
                        when: d.when,
                        place: d.place,
                        country: d.country,
                        durationMin: d.durationMin,
                        maxDepth: d.maxDepth),
            ],
        null);

/// The dives of a dive-log XML. They stay as text until needed, and only a
/// batch at a time is read (off the main isolate).
class XmlDiveFile {
  final String _xml;
  final XmlDiveReader _reader;
  final List<(int, int)> _ranges;
  XmlDiveFile(this._xml, this._reader) : _ranges = xmlElementRanges(_xml, 'dive');

  /// No dives, or not a dive log at all.
  bool get isEmpty => _ranges.isEmpty;

  static const _batch = 20;

  /// What the file has, to review before importing, most recent first.
  /// [unreadable]: how many are broken or have no usable date, so can't be
  /// imported.
  Future<({List<DiveImportRow> rows, int unreadable})> review(DivemateDb db,
      {void Function(int done, int total)? onProgress}) async {
    final rows = <DiveImportRow>[];
    await _inBatches(List.generate(_ranges.length, (i) => i), onProgress,
        (keys, texts) async {
      final read = await _summariseOffThread(texts, _reader);
      for (final (i, d) in read.indexed) {
        if (d == null) continue;
        rows.add(DiveImportRow(
            key: keys[i],
            when: d.when,
            place: d.place,
            country: d.country,
            minutes: d.durationMin,
            maxDepth: d.maxDepth,
            duplicate: db.hasDiveAt(d.when)));
      }
    });
    return (
      rows: rows..sort((a, b) => b.when.compareTo(a.when)),
      unreadable: _ranges.length - rows.length,
    );
  }

  /// Imports its dives into [db] (only those with a key in [only], if given),
  /// each batch in one transaction. Returns how many were added (not those
  /// already there), renumbering if any.
  Future<int> importInto(DivemateDb db,
      {Set<int>? only, void Function(int done, int total)? onProgress}) async {
    var added = 0;
    final keys = [
      for (var i = 0; i < _ranges.length; i++)
        if (only == null || only.contains(i)) i,
    ];
    await _inBatches(keys, onProgress, (_, texts) async {
      final dives = await _readOffThread(texts, _reader);
      added += db.inTransaction(
          () => dives.nonNulls.where(db.importExternalDive).length);
    });
    if (added > 0) db.autoRenumber();
    return added;
  }

  Future<void> _inBatches(
      List<int> keys,
      void Function(int done, int total)? onProgress,
      Future<void> Function(List<int> keys, List<String> texts) run) async {
    for (var i = 0; i < keys.length; i += _batch) {
      final part = keys.skip(i).take(_batch).toList();
      await run(part, [
        for (final k in part) _xml.substring(_ranges[k].$1, _ranges[k].$2),
      ]);
      onProgress?.call(i + part.length, keys.length);
      await Future<void>.delayed(Duration.zero); // lets the bar move
    }
  }
}
