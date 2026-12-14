/// Still image of the map around a point (same Esri satellite tiles as
/// [SiteMap]) with a pin on it, for documents such as the dive PDF.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;

import 'package:pandive/core/widgets/site_map.dart';

const _tile = 256;

/// PNG of [width]×[height] pixels centred on the point, or null when the map
/// can't be downloaded (offline, server error, timeout).
Future<Uint8List?> siteMapPng(
  double lat,
  double lon, {
  int zoom = 12,
  int width = 560,
  int height = 360,
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  try {
    final (cx, cy) = worldPixel(lat, lon, zoom);
    final left = cx - width / 2, top = cy - height / 2;
    final n = 1 << zoom;
    final jobs = <Future<(ui.Image, ui.Image?, ui.Offset)>>[];
    for (var ty = (top / _tile).floor(); ty * _tile < top + height; ty++) {
      if (ty < 0 || ty >= n) continue; // beyond the poles
      for (var tx = (left / _tile).floor(); tx * _tile < left + width; tx++) {
        final at = ui.Offset(tx * _tile - left, ty * _tile - top);
        jobs.add(_loadTile(c, zoom, tx % n, ty, at));
      }
    }
    final tiles = await Future.wait(jobs);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    // Whole-pixel positions: no seams between tiles.
    ui.Offset snap(ui.Offset o) =>
        ui.Offset(o.dx.roundToDouble(), o.dy.roundToDouble());
    for (final (image, _, at) in tiles) {
      canvas.drawImage(image, snap(at), ui.Paint());
    }
    for (final (_, labels, at) in tiles) {
      if (labels != null) canvas.drawImage(labels, snap(at), ui.Paint());
    }
    _drawPin(canvas, ui.Offset(width / 2, height / 2));
    final out = await recorder.endRecording().toImage(width, height);
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    return png?.buffer.asUint8List();
  } catch (_) {
    return null; // the map is optional: the caller goes on without it
  } finally {
    if (client == null) c.close();
  }
}

/// Web Mercator position of a point, in pixels of the whole map at [zoom].
(double, double) worldPixel(double lat, double lon, int zoom) {
  final size = (_tile * (1 << zoom)).toDouble();
  final s = math.sin(lat.clamp(-85.05112878, 85.05112878) * math.pi / 180);
  return (
    (lon + 180) / 360 * size,
    (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * size,
  );
}

// Satellite tile + place names. The names are optional, the image isn't.
Future<(ui.Image, ui.Image?, ui.Offset)> _loadTile(
    http.Client c, int z, int x, int y, ui.Offset at) async {
  final labels =
      _fetch(c, esriLabelsUrl, z, x, y).then<ui.Image?>((i) => i).catchError(
            (_) => null,
          );
  final image = await _fetch(c, esriImageryUrl, z, x, y);
  return (image, await labels, at);
}

Future<ui.Image> _fetch(
    http.Client c, String template, int z, int x, int y) async {
  final url = template
      .replaceFirst('{z}', '$z')
      .replaceFirst('{y}', '$y')
      .replaceFirst('{x}', '$x');
  final r = await c.get(Uri.parse(url), headers: const {
    'User-Agent': 'org.drslump.pandive'
  }).timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) {
    throw http.ClientException('HTTP ${r.statusCode}', Uri.parse(url));
  }
  final codec = await ui.instantiateImageCodec(r.bodyBytes);
  return (await codec.getNextFrame()).image;
}

// Red map pin whose tip is at [tip].
void _drawPin(ui.Canvas canvas, ui.Offset tip) {
  const r = 17.0;
  final head = tip.translate(0, -40);
  final pin = ui.Path()
    ..moveTo(tip.dx, tip.dy)
    ..quadraticBezierTo(head.dx - r, head.dy + 20, head.dx - r, head.dy)
    ..arcToPoint(head.translate(r, 0), radius: const ui.Radius.circular(r))
    ..quadraticBezierTo(head.dx + r, head.dy + 20, tip.dx, tip.dy)
    ..close();
  canvas
    ..drawShadow(pin, const ui.Color(0xFF000000), 4, false)
    ..drawPath(pin, ui.Paint()..color = const ui.Color(0xFFD32F2F))
    ..drawPath(
        pin,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const ui.Color(0xFFFFFFFF))
    ..drawCircle(head, 6, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
}
