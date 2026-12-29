/// PDF document of a dive: all its data, the profile chart, the cylinders,
/// the location of the site (coordinates + map) and the notes.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:pandive/core/text/date_formats.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/geo/coords.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/site_map.dart' show esriAttribution;
import 'package:pandive/features/dives/logic/dive_metrics.dart';
import 'package:pandive/features/dives/logic/export/dive_pdf_chart.dart';
import 'package:pandive/features/dives/logic/export/dive_pdf_parts.dart';
import 'package:pandive/features/dives/logic/export/profile_table.dart';
import 'package:pandive/features/dives/logic/export/sample_period.dart';
import 'package:pandive/features/dives/logic/surface_interval.dart';
import 'package:pandive/features/dives/widgets/detail/gas_segments.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Coordinates for people: DMS plus decimal degrees, or null without them.
String? coordsText(double? lat, double? lon) {
  if (lat == null || lon == null) return null;
  final dms = [
    formatCoord(lat, isLat: true, style: CoordStyle.dms),
    formatCoord(lon, isLat: false, style: CoordStyle.dms),
  ].join('  ');
  return '$dms\n${lat.toStringAsFixed(6)}, ${lon.toStringAsFixed(6)}';
}

/// Builds the PDF. [mapPng] is an optional image; [withData]
/// adds the table with the samples of the profile, one of every [sampleStep].
Future<Uint8List> buildDivePdf({
  required DivemateDb db,
  required Dive dive,
  required AppLocalizations t,
  Uint8List? mapPng,
  bool withData = false,
  int sampleStep = 1,
}) async {
  final profile = db.diveProfile(dive.id);
  final site = dive.placeId == null ? null : db.getSite(dive.placeId!);
  final port = db.divePort(dive.id);
  final cyls = db.diveTanks(dive.id);
  final m = DiveMetrics.of(db, dive, profile, cyls);
  final facts = m.facts;
  final surfint = surfaceIntervalMinutes(db, dive);
  final place = dive.place ?? site?.name;

  String? f(double? v, String unit, [int digits = 1]) =>
      v == null ? null : '${v.toStringAsFixed(digits)} $unit';
  final duration =
      dive.durationMin == null ? null : '${dive.durationMin!.round()} min';

  final title = pdfText([
    if (dive.number != null) '#${dive.number}',
    place ?? t.dive,
  ].join('  '));
  final date = dive.date == null
      ? ''
      : dayTimeFormat(t.localeName).format(dive.date!);

  final siteFields = pdfFields([
    (t.fieldSite, place),
    (t.fieldCountry, dive.country ?? site?.country),
    (t.fieldRegion, site?.region),
    (t.coordinates, coordsText(site?.lat, site?.lon)),
    ...pdfOptional([
      (t.fieldStretchOfWater, site?.waterName),
      (
        t.port,
        port == null
            ? null
            : [port.name, ?coordsText(port.lat, port.lon)].join('\n')
      ),
    ]),
  ], columns: mapPng == null ? 3 : 1);

  final data = !withData || profile == null
      ? null
      : ProfileTable.of(profile, db.gasPerSample(dive.id), cyls, t)
          .every(sampleStep);

  final pdf = pw.Document(
    title: title,
    creator: 'PanDive',
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')),
      bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf')),
    ),
  );
  pdf.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    maxPages: 1000, // default 20: not enough for the data table
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    footer: (c) => pw.Container(
      alignment: pw.Alignment.centerRight,
      padding: const pw.EdgeInsets.only(top: 6),
      child: pw.Text('PanDive · ${c.pageNumber}/${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: pdfMuted)),
    ),
    build: (_) => [
      pw.Text(title,
          style: pw.TextStyle(
              fontSize: 20, color: pdfAccent, fontWeight: pw.FontWeight.bold)),
      if (date.isNotEmpty)
        pw.Text(date, style: const pw.TextStyle(fontSize: 11, color: pdfMuted)),
      pdfKeyFigures([
        (t.statMaxDepth, f(facts.maxDepth, 'm')),
        (t.statAvgDepth, f(facts.avgDepth, 'm')),
        (t.statDuration, duration),
        (t.statTempMin, f(facts.minTemp, '°C')),
      ]),
      if (profile != null && !profile.isEmpty)
        pdfProfileChart(
            profile,
            buildGasChanges(db.gasPerSample(dive.id), profile.timesMinutes,
                cyls, t.gasAir)),
      pdfHeading(t.dive),
      ...pdfFields([
        (t.fieldBuddy, _buddies(db, dive)),
        (t.diveType, dive.diveType),
        (t.tags, db.effectiveTagsForDive(dive.id).map((x) => x.name).join(', ')),
        (t.fieldSurfaceInt, surfint == null ? null : formatInterval(surfint)),
        (t.statTempAvg, f(m.avgTemp, '°C')),
        (t.statComputer, dive.computer),
        // Not in the detail, or only there when set.
        ...pdfOptional([
          (t.statWeight, (dive.weight ?? 0) > 0 ? f(dive.weight, 'kg') : null),
          (t.fieldAirTempC, dive.airTemp?.toStringAsFixed(1)),
          (t.fieldDiveMaster, dive.diveMaster),
          (t.trip, db.tripNameForDive(dive.id)),
          (t.ratingLabel, (dive.rating ?? 0) > 0 ? '${dive.rating}/5' : null),
        ]),
      ]),
      pdfHeading(t.gas),
      if (cyls.isNotEmpty) ...[
        pdfCylinders(cyls, t),
        pw.SizedBox(height: 6),
      ],
      ...pdfFields([
        (t.sacBarLabel, f(m.sac, 'bar/min')),
        (t.rmvLabel, f(m.rmv, 'l/min')),
        (t.ppo2Max, f(m.maxPpO2, 'bar', 2)),
        (t.ppheMax, f(m.maxPpHe, 'bar', 2)),
        (t.decoLabel, facts.isDeco ? t.decoYes : t.decoNo),
        if (facts.isDeco) ...[
          (t.statsMaxTts, facts.maxTts == null ? null : '${facts.maxTts} min'),
          (t.statsMaxCeiling, f(facts.maxCeiling, 'm')),
          (t.statsMaxCeilingTime, f(facts.ceilingMinutes, 'min')),
        ],
      ], columns: 4),
      pw.Inseparable(
        child: pw.Column(children: [
          pdfHeading(t.location),
          if (mapPng == null) ...siteFields else _besideMap(siteFields, mapPng),
        ]),
      ),
      if (pdfText(dive.comments ?? '').isNotEmpty) ...[
        pdfHeading(t.notes),
        pw.Text(pdfText(dive.comments!),
            overflow: pw.TextOverflow.span,
            style: const pw.TextStyle(fontSize: 10.5)),
      ],
      if (data != null) ...[
        pw.NewPage(),
        pdfHeading(sampleStep <= 1
            ? t.profileData
            : '${t.profileData} · '
                '${samplePeriodLabel(sampleStep * profile!.intervalSeconds, t)}'),
        pdfSamples(data),
      ],
    ],
  ));
  return pdf.save();
}

// Site data on the left, small map on the right.
pw.Widget _besideMap(List<pw.Widget> fields, Uint8List mapPng) => pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: fields),
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Image(pw.MemoryImage(mapPng), width: 240),
            pw.Text(esriAttribution,
                style: const pw.TextStyle(fontSize: 6, color: pdfMuted)),
          ],
        ),
      ],
    );

// Linked buddies or, in old logbooks without links, the plain text.
String? _buddies(DivemateDb db, Dive dive) {
  final linked = db.diveBuddies(dive.id).map((b) => b.name).join(', ');
  return linked.isEmpty ? dive.buddy : linked;
}
