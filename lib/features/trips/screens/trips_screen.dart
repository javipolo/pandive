/// List of dive trips: create, rename, delete and open the detail.
library;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'package:pandive/core/text/date_formats.dart';
import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/widgets/dialogs/name_dialog.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/core/widgets/multi_select.dart';
import 'package:pandive/core/widgets/rename_delete_menu.dart';
import 'package:pandive/core/widgets/selection_bar.dart';
import 'package:pandive/features/trips/logic/export_trip.dart';
import 'package:pandive/features/trips/widgets/export_trips_dialog.dart';
import 'package:pandive/features/trips/screens/trip_detail_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:pandive/core/platform.dart';

class TripsScreen extends StatefulWidget {
  final DivemateDb db;
  final Settings settings;
  const TripsScreen({super.key, required this.db, required this.settings});

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen>
    with MultiSelect {
  late List<Trip> _trips = widget.db.listTrips();
  bool _desc = true; // listTrips already comes in descending date order

  void _reload() => setState(() => _trips = widget.db.listTrips());

  Future<void> _exportSel() async {
    final trips = [for (final tr in _trips) if (selected.contains(tr.id)) tr];
    if (trips.isEmpty) return;
    final profiles = await showExportTripsDialog(context, trips);
    if (profiles == null || !mounted) return;
    final f = await withProgress(context, AppLocalizations.of(context).working,
        () => buildTripsDdb(widget.db, trips, withProfiles: profiles));
    if (f != null) await shareOrSaveFile(f);
    clearSelection();
  }

  // Current order (listTrips is descending; for ascending it's reversed).
  List<Trip> get _ordered => _desc ? _trips : _trips.reversed.toList();

  Future<void> _add() async {
    final name = await nameDialog(context, AppLocalizations.of(context).newTrip);
    if (name != null && name.isNotEmpty) {
      widget.db.createTrip(name);
      _reload();
    }
  }

  Future<void> _rename(Trip tr) async {
    final name = await nameDialog(context, AppLocalizations.of(context).rename,
        initial: tr.name);
    if (name != null && name.isNotEmpty) {
      widget.db.renameTrip(tr.id, name);
      _reload();
    }
  }

  Future<void> _delete(Trip tr) async {
    final t = AppLocalizations.of(context);
    if (!await confirmDialog(context, t.deleteTripConfirm(tr.name),
        confirmLabel: t.delete)) {
      return;
    }
    widget.db.deleteTrip(tr.id);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final fmt = dayFormat(Localizations.localeOf(context).languageCode);
    return Scaffold(
      appBar: AppBar(title: Text(t.trips), actions: [
        if (_trips.isNotEmpty)
          IconButton(
            tooltip: t.sortOrder,
            icon: Icon(_desc ? Icons.arrow_downward : Icons.arrow_upward),
            onPressed: () => setState(() => _desc = !_desc),
          ),
      ]),
      floatingActionButton: selecting
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: Text(t.newTrip),
            ),
      body: _trips.isEmpty
          ? Center(child: Text(t.noTrips))
          : Column(children: [
              if (selecting)
                SelectionBar(count: selected.length, onClose: clearSelection, actions: [
                  if (!isWeb)
                    IconButton(
                        tooltip: t.exportTrip,
                        icon: const Icon(Icons.share),
                        onPressed: _exportSel),
                ]),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 88),
                  children: _rows(context, t, fmt),
                ),
              ),
            ]),
    );
  }

  // Rows with a header per year (trip year = date of the last dive).
  List<Widget> _rows(BuildContext context, AppLocalizations t, DateFormat fmt) {
    final cs = Theme.of(context).colorScheme;
    final out = <Widget>[];
    int? lastYear;
    for (final tr in _ordered) {
      final year = (tr.lastDate ?? tr.firstDate)?.year;
      if (year != lastYear) {
        lastYear = year;
        out.add(Container(
          width: double.infinity,
          color: cs.primaryContainer,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(year?.toString() ?? '—',
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: cs.onPrimaryContainer)),
        ));
      }
      out.add(_tile(tr, t, fmt));
    }
    return out;
  }

  Widget _tile(Trip tr, AppLocalizations t, DateFormat fmt) {
    final range = tr.firstDate == null
        ? null
        : tr.lastDate == null || tr.lastDate == tr.firstDate
            ? fmt.format(tr.firstDate!)
            : '${fmt.format(tr.firstDate!)} – ${fmt.format(tr.lastDate!)}';
    final sub = [
      ?range,
      t.diveCountLabel(tr.diveCount),
      if (tr.buddyCount > 0) t.buddyCountLabel(tr.buddyCount),
    ].join(' · ');
    final isSelected = selected.contains(tr.id);
    return ListTile(
      selected: isSelected,
      leading: CircleAvatar(
          child: Icon(isSelected ? Icons.check : Icons.luggage)),
      title: Text(tr.name),
      subtitle: Text(sub),
      onLongPress: () => startSelecting(tr.id),
      onTap: selecting
          ? () => toggleSelected(tr.id)
          : () async {
              await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => TripDetailScreen(
                    db: widget.db, settings: widget.settings, trip: tr),
              ));
              _reload();
            },
      trailing: selecting
          ? null
          : RenameDeleteMenu(
              onRename: () => _rename(tr), onDelete: () => _delete(tr)),
    );
  }
}
