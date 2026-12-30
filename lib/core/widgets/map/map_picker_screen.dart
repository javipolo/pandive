/// Location picker: move the map (fixed crosshair at the centre) and save the
/// centre. "My location" button (GPS) and search by name (Nominatim geocoding).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'package:pandive/core/widgets/site_map.dart';
import 'package:pandive/features/sites/logic/find_place.dart';
import 'package:pandive/l10n/app_localizations.dart';

Future<LatLng?> pickLocation(BuildContext context, LatLng? initial) =>
    Navigator.of(context).push<LatLng>(MaterialPageRoute(
      builder: (_) => MapPickerScreen(initial: initial),
    ));

class MapPickerScreen extends StatefulWidget {
  final LatLng? initial;
  const MapPickerScreen({super.key, this.initial});

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  final _ctrl = MapController();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _myLocation() async {
    final messenger = ScaffoldMessenger.of(context);
    final denied = AppLocalizations.of(context).locationDenied;
    try {
      final pos = await _position();
      if (pos != null) return _show(LatLng(pos.latitude, pos.longitude), 15);
    } catch (e) {
      debugPrint('Location: $e'); // no fix, or it went off meanwhile
    }
    messenger.showSnackBar(SnackBar(content: Text(denied)));
  }

  // Null: location is off or not allowed.
  Future<Position?> _position() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    return perm == LocationPermission.denied ||
            perm == LocationPermission.deniedForever
        ? null
        : Geolocator.getCurrentPosition();
  }

  void _show(LatLng at, double zoom) {
    if (mounted) _ctrl.move(at, zoom);
  }

  Future<void> _doSearch() async {
    final q = _search.text.trim();
    if (q.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final t = AppLocalizations.of(context);
    final focus = FocusScope.of(context);
    try {
      final found = await findPlace(q);
      if (found != null) {
        _show(found, 13);
        return focus.unfocus();
      }
      messenger.showSnackBar(SnackBar(content: Text(t.searchNoResults)));
    } catch (e) {
      debugPrint('Place search: $e');
      messenger.showSnackBar(SnackBar(content: Text(t.searchFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.pickLocation),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).pop(_ctrl.camera.center),
            icon: const Icon(Icons.check),
            label: Text(t.save),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _myLocation,
        child: const Icon(Icons.my_location),
      ),
      body: Stack(
        children: [
          SiteMap(
            controller: _ctrl,
            center: widget.initial ?? const LatLng(20, 0),
            zoom: widget.initial == null ? 2 : 13,
          ),
          // Fixed crosshair: the pin always points at the map centre.
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 40),
                child: Icon(Icons.location_on, color: Colors.red, size: 44),
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: SearchBar(
              controller: _search,
              hintText: t.searchPlace,
              leading: const Icon(Icons.search),
              onSubmitted: (_) => _doSearch(),
            ),
          ),
        ],
      ),
    );
  }
}
