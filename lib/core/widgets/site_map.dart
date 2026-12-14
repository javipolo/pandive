/// Reusable map with Esri World Imagery satellite tiles (free, no
/// API key, with attribution). Used by the location picker and the viewer of
/// sites.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

const esriImageryUrl =
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
// Reference layer (transparent): names of countries, regions and towns.
const esriLabelsUrl =
    'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}';
/// Credit the tiles require wherever they are shown.
const esriAttribution =
    'Esri, Maxar, Earthstar Geographics, GIS User Community';

class SiteMap extends StatelessWidget {
  final LatLng center;
  final double zoom;
  final List<Marker> markers;
  final void Function(LatLng)? onTap;
  final MapController? controller;
  /// If 2+ points are given, fits the map to show them all.
  final List<LatLng>? fitBounds;
  /// Line joining points in order (e.g. a trip's route).
  final List<LatLng>? route;
  const SiteMap({
    super.key,
    required this.center,
    this.zoom = 6,
    this.markers = const [],
    this.onTap,
    this.controller,
    this.fitBounds,
    this.route,
  });

  @override
  Widget build(BuildContext context) {
    final fit = fitBounds;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: center,
        initialZoom: zoom,
        initialCameraFit: (fit != null && fit.length >= 2)
            ? CameraFit.coordinates(
                coordinates: fit, padding: const EdgeInsets.all(48))
            : null,
        minZoom: 2,
        maxZoom: 19,
        onTap: onTap == null ? null : (_, p) => onTap!(p),
      ),
      children: [
        TileLayer(
          urlTemplate: esriImageryUrl,
          userAgentPackageName: 'org.drslump.pandive',
          maxNativeZoom: 19,
        ),
        TileLayer(
          urlTemplate: esriLabelsUrl,
          userAgentPackageName: 'org.drslump.pandive',
          maxNativeZoom: 19,
          tileDisplay: const TileDisplay.fadeIn(),
        ),
        if (route != null && route!.length >= 2)
          PolylineLayer(polylines: [
            Polyline(
                points: route!,
                strokeWidth: 3,
                color: Colors.amber),
          ]),
        if (markers.isNotEmpty) MarkerLayer(markers: markers),
        const RichAttributionWidget(
          attributions: [
            TextSourceAttribution(esriAttribution),
          ],
        ),
      ],
    );
  }
}
