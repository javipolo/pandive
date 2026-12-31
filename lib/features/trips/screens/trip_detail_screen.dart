/// Trip detail: access to its dives and map, ports (departure/arrival) and
/// buddies (editable).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/features/trips/logic/trip_route.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/buddies/screens/buddy_picker_screen.dart';
import 'package:pandive/features/dives/screens/filtered_dives_screen.dart';
import 'package:pandive/features/sites/screens/sites_map_screen.dart';
import 'package:pandive/features/stats/screens/selection_stats_screen.dart';
import 'package:pandive/features/trips/logic/export_trip.dart';
import 'package:pandive/features/trips/widgets/trip_ports_section.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/widgets/report_errors.dart';

class TripDetailScreen extends StatefulWidget {
  final DivemateDb db;
  final Settings settings;
  final Trip trip;
  const TripDetailScreen(
      {super.key,
      required this.db,
      required this.settings,
      required this.trip});

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen> {
  late List<Buddy> _buddies = widget.db.tripBuddies(widget.trip.id);

  late int _diveCount = widget.trip.diveCount;

  Future<void> _openDives() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => FilteredDivesScreen(
        db: widget.db,
        settings: widget.settings,
        title: widget.trip.name,
        loader: () => widget.db.listDivesByTrip(widget.trip.id),
      ),
    ));
    if (!mounted) return; // dives may have been deleted there
    setState(() =>
        _diveCount = widget.db.listDivesByTrip(widget.trip.id).length);
  }

  Future<void> _editBuddies() async {
    final picked = await Navigator.of(context).push<List<Buddy>>(
      MaterialPageRoute(
        builder: (_) => BuddyPickerScreen(
            db: widget.db, selectedIds: [for (final b in _buddies) b.id]),
      ),
    );
    if (picked != null && mounted) await _setBuddies(picked.map((b) => b.id));
  }

  void _openMap() {
    final t = AppLocalizations.of(context);
    final dives = widget.db.listDivesByTrip(widget.trip.id);
    final sites = tripRoute(dives, widget.db.listSites());
    final ports = widget.db.tripPorts(widget.trip.id);
    final divePorts = widget.db.portsForDives([for (final d in dives) d.id]);
    final anyPort = [ports.departure, ports.arrival, ...divePorts]
        .any((p) => p != null && p.hasCoords);
    if (sites.isEmpty && !anyPort) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.noLocatedSites)));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SitesMapScreen(
          db: widget.db,
          onOpenDives: (s) =>
              openSiteDives(context, widget.db, widget.settings, s),
          sites: sites,
          title: widget.trip.name,
          connect: true,
          departure: ports.departure,
          arrival: ports.arrival,
          ports: divePorts),
    ));
  }

  void _openStats() {
    final dives = widget.db.listDivesByTrip(widget.trip.id);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SelectionStatsScreen(
          db: widget.db, dives: dives, title: widget.trip.name),
    ));
  }

  void _fromDives() {
    final ids = <int>{for (final b in _buddies) b.id};
    for (final d in widget.db.listDivesByTrip(widget.trip.id)) {
      for (final b in widget.db.diveBuddies(d.id)) {
        ids.add(b.id);
      }
    }
    _setBuddies(ids);
  }

  Future<void> _setBuddies(Iterable<int> ids) => reportSaveErrors(context, () {
        widget.db.setTripBuddies(widget.trip.id, ids);
        setState(() => _buddies = widget.db.tripBuddies(widget.trip.id));
      });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.trip.name), actions: [
        if (!isWeb)
          IconButton(
            tooltip: t.exportTrip,
            icon: const Icon(Icons.share),
            onPressed: () => exportTrips(context, widget.db, [widget.trip]),
          ),
      ]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.scuba_diving),
            title: Text(t.divesWith(widget.trip.name)),
            subtitle: Text(t.diveCountLabel(_diveCount)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openDives,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.map_outlined),
            title: Text(t.viewOnMap),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openMap,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.bar_chart),
            title: Text(t.navStats),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openStats,
          ),
          const Divider(),
          TripPortsSection(db: widget.db, tripId: widget.trip.id),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: Text(t.buddies,
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              TextButton.icon(
                onPressed: _fromDives,
                icon: const Icon(Icons.auto_awesome),
                label: Text(t.tripBuddiesFromDives),
              ),
              IconButton(
                  tooltip: t.edit,
                  icon: const Icon(Icons.edit),
                  onPressed: _editBuddies),
            ],
          ),
          if (_buddies.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(t.noBuddies),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final b in _buddies) Chip(label: Text(b.name)),
              ],
            ),
        ],
      ),
    );
  }
}
