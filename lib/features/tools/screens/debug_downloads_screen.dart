/// DEBUG: makes a dive the last one downloaded from a computer and deletes the
/// later ones, to be able to test "download new dives".
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/text/date_formats.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/l10n/app_localizations.dart';

class DebugDownloadsScreen extends StatefulWidget {
  final DivemateDb db;
  const DebugDownloadsScreen({super.key, required this.db});

  @override
  State<DebugDownloadsScreen> createState() => _DebugDownloadsScreenState();
}

class _DebugDownloadsScreenState extends State<DebugDownloadsScreen> {
  late final List<DiveComputerRef> _computers = widget.db.listComputers();
  late String? _device = _computers.isNotEmpty ? _computers.first.address : null;
  late List<Dive> _dives = widget.db.listDives();

  Future<void> _set(Dive d) async {
    final t = AppLocalizations.of(context);
    final n = '${d.number ?? '—'}';
    final msg = widget.db.diveFingerprint(d.id) != null
        ? t.debugSyncConfirm(n)
        : t.debugSyncConfirmNoFingerprint(n);
    if (!await confirmDialog(context, msg, confirmLabel: t.confirm)) return;
    widget.db.rewindDownloadsTo(d.id, _device!);
    bumpDataRevision(); // it deletes dives
    if (!mounted) return;
    setState(() => _dives = widget.db.listDives());
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t.done)));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final fmt =
        dayFormat(Localizations.localeOf(context).languageCode);
    return Scaffold(
      appBar: AppBar(title: Text(t.debugSyncPoint)),
      body: _device == null
          ? Center(child: Text(t.noComputers))
          : Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: DropdownButtonFormField<String>(
                  initialValue: _device,
                  decoration: InputDecoration(
                      labelText: t.statComputer,
                      border: const OutlineInputBorder()),
                  items: [
                    for (final c in _computers)
                      DropdownMenuItem(value: c.address, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _device = v),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: _dives.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final d = _dives[i];
                    return ListTile(
                      leading:
                          CircleAvatar(child: Text(d.number?.toString() ?? '—')),
                      title: Text(d.place ?? '—'),
                      subtitle:
                          Text(d.date != null ? fmt.format(d.date!) : '—'),
                      onTap: () => _set(d),
                    );
                  },
                ),
              ),
            ]),
    );
  }
}
