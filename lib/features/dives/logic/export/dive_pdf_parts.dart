/// Building blocks of the dive PDF: section heading, label/value grid, key
/// figures strip, cylinder table and profile samples table.
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/export/profile_table.dart';
import 'package:pandive/l10n/app_localizations.dart';

const pdfAccent = PdfColor.fromInt(0xFF00677E);
const pdfMuted = PdfColor.fromInt(0xFF5F6B70);
const _line = PdfColor.fromInt(0xFFD5DDE0);
const _tint = PdfColor.fromInt(0xFFEAF3F5);

typedef PdfField = (String label, String? value);

/// Text the PDF font can draw: without emoji (they'd come out as boxes) or
/// carriage returns.
String pdfText(String s) => s
    .replaceAll('\r\n', '\n')
    .replaceAll(
        RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
            unicode: true),
        '')
    .trim();

/// Only the [fields] that have a value.
List<PdfField> pdfOptional(List<PdfField> fields) =>
    fields.where(_filled).toList();

bool _filled(PdfField f) => f.$2 != null && pdfText(f.$2!).isNotEmpty;

pw.Widget pdfHeading(String text) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 12, bottom: 5),
      padding: const pw.EdgeInsets.only(bottom: 2),
      decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: pdfAccent))),
      width: double.infinity,
      child: pw.Text(text,
          style: pw.TextStyle(
              fontSize: 12, color: pdfAccent, fontWeight: pw.FontWeight.bold)),
    );

pw.Widget _field(PdfField f) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(f.$1, style: const pw.TextStyle(fontSize: 8, color: pdfMuted)),
        pw.Text(_filled(f) ? pdfText(f.$2!) : '—',
            style: const pw.TextStyle(fontSize: 10.5)),
      ],
    );

/// Rows of [columns] label/value cells; "—" without a value, like the detail
/// screen (see [pdfOptional] to leave them out).
List<pw.Widget> pdfFields(List<PdfField> shown, {int columns = 3}) {
  return [
    for (var i = 0; i < shown.length; i += columns)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + columns; j++)
              pw.Expanded(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.only(right: 10),
                  child: j < shown.length ? _field(shown[j]) : pw.SizedBox(),
                ),
              ),
          ],
        ),
      ),
  ];
}

/// Tinted strip with the main figures of the dive.
pw.Widget pdfKeyFigures(List<PdfField> fields) => pw.Container(
      margin: const pw.EdgeInsets.symmetric(vertical: 10),
      padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: const pw.BoxDecoration(
          color: _tint,
          borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
      child: pw.Row(children: [
        for (final f in fields)
          pw.Expanded(
            child: pw.Column(children: [
              pw.Text(f.$2 ?? '—',
                  style: pw.TextStyle(
                      fontSize: 15, fontWeight: pw.FontWeight.bold)),
              pw.Text(f.$1,
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 8, color: pdfMuted)),
            ]),
          ),
      ]),
    );

/// One row per cylinder: name, gas, size, material and pressures.
pw.Widget pdfCylinders(List<Cylinder> cyls, AppLocalizations t) {
  String n(double? v) => v == null
      ? ''
      : v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);
  return pw.TableHelper.fromTextArray(
    border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
    headerDecoration: const pw.BoxDecoration(color: _tint),
    headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
    cellStyle: const pw.TextStyle(fontSize: 10),
    cellAlignment: pw.Alignment.centerLeft,
    headerAlignment: pw.Alignment.centerLeft,
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
    headers: [
      t.name, t.gas, t.liters, t.material, t.pressureIn, t.pressureOut, //
    ],
    data: [
      for (final (i, c) in cyls.indexed)
        [
          pdfText(c.name ?? t.tankN(i + 1)),
          c.gasLabel(t.gasAir),
          n(c.size),
          switch (c.material) {
            TankMaterial.steel => t.steel,
            TankMaterial.aluminium => t.aluminium,
            null => '',
          },
          n(c.pressureStart),
          n(c.pressureEnd),
        ],
    ],
  );
}

/// One row per profile sample; the header repeats on every page.
pw.Widget pdfSamples(ProfileTable data) {
  // Built by hand (not TableHelper) to share one style object per cell: a
  // long dive has thousands of them.
  const style = pw.TextStyle(fontSize: 8);
  final bold = pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold);
  pw.Widget cell(String s, pw.TextStyle style) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
        child: pw.Text(s, style: style),
      );
  return pw.Table(
    // Fixed shares: measuring every cell on every page would be very slow.
    defaultColumnWidth: const pw.FlexColumnWidth(),
    columnWidths: {
      for (final (i, c) in data.columns.indexed)
        if (c.values.any((v) => v is String)) // gas names need more room
          i + 1: const pw.FlexColumnWidth(1.6),
    },
    border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.4)),
    children: [
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: _tint),
        children: [
          cell(data.timeLabel, bold),
          for (final c in data.columns) cell(c.header, bold),
        ],
      ),
      for (var i = 0; i < data.length; i++)
        pw.TableRow(children: [
          cell(minSec(data.seconds[i]), style),
          for (final c in data.columns) cell(c.text(i), style),
        ]),
    ],
  );
}
