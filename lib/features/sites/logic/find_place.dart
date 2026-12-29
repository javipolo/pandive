/// Finds a place by name (OpenStreetMap's Nominatim).
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Where [name] is, or null if there is no such place. Throws if it can't be
/// asked (offline, server error, timeout).
Future<LatLng?> findPlace(String name, {http.Client? client}) async {
  final uri = Uri.https('nominatim.openstreetmap.org', '/search',
      {'format': 'json', 'limit': '1', 'q': name});
  final get = client?.get ?? http.get;
  final res = await get(uri,
          headers: {'User-Agent': 'Pandive/1.0 (dive logbook)'})
      .timeout(const Duration(seconds: 15));
  if (res.statusCode != 200) {
    throw http.ClientException('HTTP ${res.statusCode}', uri);
  }
  final places = jsonDecode(res.body) as List<dynamic>;
  if (places.isEmpty) return null;
  final p = places.first as Map<String, dynamic>;
  return LatLng(
      double.parse(p['lat'] as String), double.parse(p['lon'] as String));
}
