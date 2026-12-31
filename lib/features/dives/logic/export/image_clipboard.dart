/// Copy a PNG image to the clipboard. Flutter only copies text: on Linux
/// the native runner does it (channel `pandive/clipboard`, GTK).
library;


import 'package:flutter/services.dart';
import 'package:pandive/core/platform.dart';

const _channel = MethodChannel('pandive/clipboard');

/// Can images be copied on this platform?
bool get canCopyImages => isLinux;

/// Copies [png] to the clipboard (only if [canCopyImages]). Returns false if
/// the system didn't take it.
Future<bool> copyPngToClipboard(Uint8List png) async =>
    await _channel.invokeMethod<bool>('copyImage', png) ?? false;
