/// Paints a widget off-screen and captures it as a PNG image.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// PNG of [child], drawn with [theme] (default: the current one). The child
/// sets its own size. Null if it could not be captured.
Future<Uint8List?> renderWidgetPng(
  BuildContext context,
  Widget child, {
  ThemeData? theme,
  double pixelRatio = 2,
}) async {
  final overlay = Overlay.of(context);
  final data = theme ?? Theme.of(context);
  final key = GlobalKey();
  // Place the widget just below the viewport (invisible) with a small
  // offset: a huge offset corrupts the layer on capture ("tiled" image).
  final below = MediaQuery.sizeOf(context).height + 20;
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: 0,
      top: below,
      child: Theme(
        data: data,
        child: Material(child: RepaintBoundary(key: key, child: child)),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    // Wait for real frames so layout + the chart's entry animation finish
    // (debugNeedsPaint won't do: in release it's always false).
    for (var i = 0; i < 10; i++) {
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    final ro = key.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary) return null;
    final image = await ro.toImage(pixelRatio: pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes?.buffer.asUint8List();
  } finally {
    entry.remove();
  }
}
