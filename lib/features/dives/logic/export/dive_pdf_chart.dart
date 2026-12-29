/// Profile chart of the dive PDF, drawn as vectors with the same look and
/// scales as [ProfileChart]: depth, temperature, deco ceiling, gas switches.
/// (Not a capture of the widget: that depends on the screen and the GPU.)
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/widgets/detail/profile_chart_axes.dart';
import 'package:pandive/features/dives/widgets/detail/gas_segments.dart';

const _depth = PdfColor.fromInt(0xFF00677E);
const _water = PdfColor.fromInt(0xFFBAD3D9);
const _temp = PdfColor.fromInt(0xFFE53935);
const _grid = PdfColor.fromInt(0xFFD5DDE0);

const _width = 531.0, _height = 196.0;
const _left = 30.0, _right = 30.0, _top = 6.0, _bottom = 14.0;
const _plotW = _width - _left - _right, _plotH = _height - _top - _bottom;

pw.Widget pdfProfileChart(DiveProfile p, List<GasChange> gasChanges) {
  final deepest = p.depths.reduce((a, b) => a > b ? a : b);
  final depthStep = niceStep(deepest, 5);
  final bottom =
      deepest <= 0 ? depthStep : (deepest / depthStep).ceil() * depthStep;
  final end = p.timesMinutes.last > 0 ? p.timesMinutes.last : 1.0;
  final timeStep = niceStep(end, 6);
  final (tLo, tHi) =
      p.hasTemp ? tempRange(p.temps.whereType<double>()) : (0.0, 1.0);
  final tempStep = ((tHi - tLo) / 5).ceil();

  // Positions from the top left corner of the plot.
  double x(double min) => min / end * _plotW;
  double y(double depth) => depth / bottom * _plotH;
  double yTemp(double v) => (tHi - v) / (tHi - tLo) * _plotH;

  void paint(PdfGraphics g, PdfPoint size) {
    // PDF coordinates grow upwards.
    void curve(Iterable<(double, double)> points) {
      var first = true;
      for (final (px, py) in points) {
        first ? g.moveTo(px, _plotH - py) : g.lineTo(px, _plotH - py);
        first = false;
      }
    }

    // Area from the surface down to [values].
    void area(List<double> values) {
      curve([
        (0.0, 0.0),
        for (var i = 0; i < values.length; i++)
          (x(p.timesMinutes[i]), y(values[i])),
        (x(p.timesMinutes[values.length - 1]), 0.0),
      ]);
      g
        ..closePath()
        ..fillPath();
    }

    g
      ..setLineJoin(PdfLineJoin.round)
      ..setFillColor(_water);
    area(p.depths);
    g
      ..setStrokeColor(_grid)
      ..setLineWidth(0.5);
    for (var d = 0.0; d <= bottom; d += depthStep) {
      g.drawLine(0, _plotH - y(d), _plotW, _plotH - y(d));
    }
    for (var m = 0.0; m <= end; m += timeStep) {
      g.drawLine(x(m), 0, x(m), _plotH);
    }
    g
      ..drawRect(0, 0, _plotW, _plotH)
      ..strokePath();
    if (p.hasDeco) {
      g
        ..saveContext()
        ..setGraphicState(const PdfGraphicState(opacity: 0.35))
        ..setFillColor(_temp);
      area(p.ceiling);
      g.restoreContext();
    }
    g
      ..setStrokeColor(_depth)
      ..setLineWidth(1.3);
    curve([
      for (var i = 0; i < p.depths.length; i++)
        (x(p.timesMinutes[i]), y(p.depths[i])),
    ]);
    g.strokePath();
    if (p.hasTemp) {
      g
        ..setStrokeColor(_temp)
        ..setLineWidth(1.1);
      curve([
        for (var i = 0; i < p.temps.length; i++)
          if (p.temps[i] != null)
            (x(p.timesMinutes[i]), yTemp(p.temps[i]!)),
      ]);
      g.strokePath();
    }
    for (final c in gasChanges) {
      g
        ..setStrokeColor(PdfColor.fromInt(c.color.toARGB32()))
        ..setLineWidth(0.9)
        ..setLineDashPattern([3, 3])
        ..drawLine(x(c.timeMin), 0, x(c.timeMin), _plotH)
        ..strokePath()
        ..setLineDashPattern();
    }
  }

  pw.Widget label(String s, {PdfColor color = PdfColors.grey800}) =>
      pw.Text(s, style: pw.TextStyle(fontSize: 7.5, color: color));

  return pw.SizedBox(
    width: _width,
    height: _height,
    child: pw.Stack(children: [
      pw.Positioned(
        left: _left,
        top: _top,
        child: pw.CustomPaint(
            size: const PdfPoint(_plotW, _plotH), painter: paint),
      ),
      for (var d = 0.0; d <= bottom; d += depthStep)
        pw.Positioned(
          right: _width - _left + 4,
          top: _top + y(d) - 4.5,
          child: label('${d.round()} m'),
        ),
      if (p.hasTemp)
        for (var v = tLo; v <= tHi; v += tempStep)
          pw.Positioned(
            left: _width - _right + 4,
            top: _top + yTemp(v) - 4.5,
            child: label('${v.round()} °C', color: _temp),
          ),
      for (var m = 0.0; m <= end; m += timeStep)
        pw.Positioned(
          left: _left + x(m) - 20,
          top: _top + _plotH + 3,
          child: pw.SizedBox(
              width: 40, child: pw.Center(child: label('${m.round()} min'))),
        ),
      for (final c in gasChanges)
        // On the side of the line where it fits.
        pw.Positioned(
          left: x(c.timeMin) < _plotW * 0.8 ? _left + x(c.timeMin) + 3 : null,
          right: x(c.timeMin) < _plotW * 0.8
              ? null
              : _right + _plotW - x(c.timeMin) + 3,
          top: _top + 3,
          child: label(c.label, color: PdfColor.fromInt(c.color.toARGB32())),
        ),
    ]),
  );
}
