/// Fills our own dives' data with a buddy's (already paired):
/// dive-list-style selection + buddy to add + confirmation.
library;

import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/widgets/dialogs/import_progress.dart';
import 'package:pandive/core/widgets/multi_select.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/features/import/logic/ddb_fill.dart';
import 'package:pandive/features/import/widgets/fill_dive_checklist.dart';
import 'package:pandive/l10n/app_localizations.dart';
Future<void> openFillFromDdb(BuildContext context, DivemateDb db,
        {String? sourcePath}) =>
    reportErrors(context,
        (t, e) => e is InvalidLogbook ? t.invalidDb : t.errorLoad('$e'), () async {
      final messenger = ScaffoldMessenger.of(context);
      final nav = Navigator.of(context);
      final t = AppLocalizations.of(context);
      final path = sourcePath ?? (await FilePicker.pickFile())?.path;
      if (path == null || !context.mounted) return;
      final r =
          await withProgress(context, t.readingDdb, () => _match(db, path));
      if (r.dives.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(t.noMatches)));
        return;
      }
      final (:dives, :matches) = r;
      await nav.push(MaterialPageRoute<void>(
          builder: (_) =>
              FillFromDdbScreen(db: db, dives: dives, matches: matches)));
    });

/// Pairs the dives of [db] with those of the .ddb at [path]. Throws
/// [InvalidLogbook] if that isn't a logbook.
Future<({List<Dive> dives, Map<int, DiveMatch> matches})> _match(
    DivemateDb db, String path) async {
  final dir = await getTemporaryDirectory();
  final tmp = await File(path).copy('${dir.path}/source.ddb');
  try {
    final source = DivemateDb.open(tmp.path, readOnly: true);
    try {
      return await matchDives(target: db, source: source);
    } finally {
      source.close();
    }
  } finally {
    await tmp.delete();
  }
}

class FillFromDdbScreen extends StatefulWidget {
  final DivemateDb db;
  final List<Dive> dives; // our dives with a match
  final Map<int, DiveMatch> matches;
  const FillFromDdbScreen(
      {super.key, required this.db, required this.dives, required this.matches});
  @override
  State<FillFromDdbScreen> createState() => _FillFromDdbScreenState();
}
class _FillFromDdbScreenState extends State<FillFromDdbScreen> {
  final _buddy = TextEditingController();
  final _selected = <int>{}; // indices into widget.dives
  @override
  void dispose() {
    _buddy.dispose();
    super.dispose();
  }

  void _toggle(int i) => setState(
      () => _selected.contains(i) ? _selected.remove(i) : _selected.add(i));

  void _toggleGroup(List<int> idx) => setState(() {
        if (idx.every(_selected.contains)) {
          _selected.removeAll(idx);
        } else {
          _selected.addAll(idx);
        }
      });

  void _toggleAll() => setState(
      () => toggleAllIn(_selected, Iterable.generate(widget.dives.length)));

  Future<void> _apply() async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmDialog(context, t.fillConfirm(_selected.length),
        confirmLabel: t.fillAction)) {
      return;
    }
    final ids = {for (final i in _selected) widget.dives[i].id};
    if (!mounted) return;
    await reportSaveErrors(context, () async {
      final n = await withProgressBar(
          context,
          t.working,
          (p) => applyDdbFill(widget.db,
              matches: widget.matches,
              selected: ids,
              buddy: _buddy.text,
              onProgress: p));
      if (!mounted) return;
      bumpDataRevision(); // refreshes the tabs (same DB open)
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(t.fillResult(n))));
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final n = _selected.length;
    return Scaffold(
      appBar: AppBar(title: Text(t.fillFromDdb)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _buddy,
            decoration: InputDecoration(
                labelText: t.buddyToAdd, border: const OutlineInputBorder()),
          ),
        ),
        CheckboxListTile(
          value: n == 0 ? false : (n == widget.dives.length ? true : null),
          tristate: true,
          onChanged: (_) => _toggleAll(),
          title: Text(t.selectAll),
        ),
        const Divider(height: 1),
        Expanded(
          child: FillDiveChecklist(
            dives: widget.dives,
            matches: widget.matches,
            selected: _selected,
            onToggle: _toggle,
            onToggleGroup: _toggleGroup,
          ),
        ),
      ]),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton.icon(
          icon: const Icon(Icons.group_add_outlined),
          label: Text('${t.fillAction} ($n)'),
          onPressed: n == 0 ? null : _apply,
        ),
      ),
    );
  }
}
