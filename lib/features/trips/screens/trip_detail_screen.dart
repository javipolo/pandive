/// Trip detail: access to its dives and map, ports (departure/arrival) and
/// buddies (editable).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/features/buddies/screens/buddy_picker_screen.dart';
import 'package:pandive/features/dives/screens/filtered_dives_screen.dart';
import 'package:pandive/features/sites/screens/sites_map_screen.dart';
import 'package:pandive/features/stats/screens/selection_stats_screen.dart';
import 'package:pandive/features/trips/logic/export_trip.dart';
import 'package:pandive/features/trips/widgets/export_trips_dialog.dart';
import 'package:pandive/features/trips/widgets/trip_ports_section.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:pandive/core/platform.dart';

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

  Future<void> _editBuddies() async {
    final picked = await Navigator.of(context).push<List<Buddy>>(
      MaterialPageRoute(
        builder: (_) => BuddyPickerScreen(
            db: widget.db, selectedIds: [for (final b in _buddies) b.id]),
      ),
    );
    if (picked == null) return;
    widget.db.setTripBuddies(widget.trip.id, [for (final b in picked) b.id]);
    setState(() => _buddies = widget.db.tripBuddies(widget.trip.id));
  }

  void _openMap() {
    final t = AppLocalizations.of(context);
    final dives = widget.db.listDivesByTrip(widget.trip.id);
    // Earliest date each site was visited during the trip (order).
    final firstAt = <int, DateTime>{};
    for (final d in dives) {
      final pid = d.placeId, date = d.date;
      if (pid == null || date == null) continue;
      final cur = firstAt[pid];
      if (cur == null || date.isBefore(cur)) firstAt[pid] = date;
    }
    final placeIds = {for (final d in dives) d.placeId};
    final sites = widget.db
        .listSites()
        .where((s) => placeIds.contains(s.id) && s.hasCoords)
        .toList()
      ..sort((a, b) {
        final da = firstAt[a.id], db2 = firstAt[b.id];
        if (da == null && db2 == null) return 0;
        if (da == null) return 1;
        if (db2 == null) return -1;
        return da.compareTo(db2);
      });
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
    widget.db.setTripBuddies(widget.trip.id, ids);
    setState(() => _buddies = widget.db.tripBuddies(widget.trip.id));
  }

  Future<void> _export() async {
    final t = AppLocalizations.of(context);
    final profiles = await showExportTripsDialog(context, [widget.trip]);
    if (profiles == null || !mounted) return;
    final f = await withProgress(context, t.working,
        () => buildTripsDdb(widget.db, [widget.trip], withProfiles: profiles));
    if (f != null) await shareOrSaveFile(f);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.trip.name), actions: [
        if (!isWeb)
          IconButton(
            tooltip: t.exportTrip,
            icon: const Icon(Icons.share),
            onPressed: _export,
          ),
      ]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.scuba_diving),
            title: Text(t.divesWith(widget.trip.name)),
            subtitle: Text(t.diveCountLabel(widget.trip.diveCount)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => FilteredDivesScreen(
                db: widget.db,
                settings: widget.settings,
                title: widget.trip.name,
                loader: () => widget.db.listDivesByTrip(widget.trip.id),
              ),
            )),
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
