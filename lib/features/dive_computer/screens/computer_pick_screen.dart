/// "Dive transfer": pick a saved computer (reconnects by MAC without
/// rescanning) or tap Search to scan and save a new one.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/services/dive_computer.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/dive_computer/logic/computer_action.dart';
import 'package:pandive/features/dive_computer/screens/download_screen.dart';
import 'package:pandive/features/dive_computer/screens/scan_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

class ComputerPickScreen extends StatefulWidget {
  final DivemateDb db;
  final Settings settings;
  const ComputerPickScreen(
      {super.key, required this.db, required this.settings});

  @override
  State<ComputerPickScreen> createState() => _ComputerPickScreenState();
}

class _ComputerPickScreenState extends State<ComputerPickScreen> {
  late List<DiveComputerRef> _list = widget.db.listComputers();

  void _reload() => setState(() => _list = widget.db.listComputers());

  Future<void> _search() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            ScanScreen(db: widget.db, settings: widget.settings)));
    if (mounted) _reload();
  }

  Future<void> _run(DiveComputerRef ref, ComputerAction action) =>
      runComputerAction(context, action,
          db: widget.db,
          settings: widget.settings,
          device: ScannedDevice(
              name: ref.name, id: ref.address, rssi: 0, likely: true));

  Future<void> _delete(DiveComputerRef ref) async {
    if (!await confirmDelete(context, ref.name)) return;
    widget.db.removeComputer(ref.address);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.diveTransfer)),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.search),
            title: Text(t.searchComputer),
            onTap: _search,
          ),
          const Divider(height: 1),
          if (_list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(t.noComputers, textAlign: TextAlign.center),
            )
          else
            for (final c in _list)
              ListTile(
                leading: const Icon(Icons.watch),
                title: Text(c.name),
                subtitle: Text(c.address),
                onTap: () => _run(c, ComputerAction.downloadNew),
                trailing: PopupMenuButton<void>(
                  itemBuilder: (_) => [
                    PopupMenuItem(
                        onTap: () => _run(c, ComputerAction.recheckRecent),
                        child: Text(t.sync)),
                    PopupMenuItem(
                        onTap: () => _run(c, ComputerAction.downloadAll),
                        child: Text(t.downloadAll)),
                    PopupMenuItem(
                        onTap: () => _run(c, ComputerAction.markImported),
                        child: Text(t.actionMarkImported)),
                    PopupMenuItem(
                        onTap: () => _delete(c), child: Text(t.delete)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
