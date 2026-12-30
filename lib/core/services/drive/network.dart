/// Current network type, for the "WiFi only" backup and sync options.
library;

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show PlatformException;
import 'package:http/http.dart' as http;

import 'package:pandive/core/platform.dart';

/// Are we on an unmetered network (WiFi or cable)? If it can't be known,
/// true (don't block because of a detector failure). Browsers can't tell
/// reliably either: always true on web.
Future<bool> onUnmeteredNetwork() async {
  if (isWeb) return true;
  try {
    final r = await Connectivity().checkConnectivity();
    return r.contains(ConnectivityResult.wifi) ||
        r.contains(ConnectivityResult.ethernet);
  } catch (e) {
    debugPrint('Network type unknown: $e');
    return true;
  }
}

/// Is [e] a connection problem (as opposed to the server refusing, a bad file
/// or a bug)?
bool isOfflineError(Object e) =>
    e is SocketException ||
    e is TimeoutException ||
    e is HandshakeException ||
    e is http.ClientException ||
    // flutter_appauth reports it only in the text
    (e is PlatformException && '$e'.toLowerCase().contains('network'));
