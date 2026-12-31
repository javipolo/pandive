/// Review before importing the SSI CSV: list of dives with
/// checkboxes. Green = new (ticked); amber = seems already present (unticked,
/// but can be ticked: the pairing is approximate). With "fill in existing"
/// the ticked amber rows complete the dive they pair with instead of adding a
/// new one (only empty fields, plus buddies and tags; profile, cylinders and
/// the rest stay). Importing goes to the refreshed dives list.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/ssi_csv_import.dart';
import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/core/widgets/dialogs/import_progress.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/widgets/review_list_scaffold.dart';
import 'package:pandive/features/import/widgets/import_dive_tile.dart';
import 'package:pandive/core/widgets/multi_select.dart';
import 'package:pandive/l10n/app_localizations.dart';

class ImportSsiScreen extends StatefulWidget {
  final DivemateDb db;
  final List<SsiPlanEntry> entries;
  final int unreadable; // rows of the file left out
  const ImportSsiScreen({super.key, required this.db, required this.entries, this.unreadable = 0});

  @override
  State<ImportSsiScreen> createState() => _ImportSsiScreenState();
}

class _ImportSsiScreenState extends State<ImportSsiScreen> {
  List<SsiPlanEntry> get _entries => widget.entries;
  // Ticked indices (rows have no id of their own).
  late final Set<int> _sel = {
    for (var i = 0; i < _entries.length; i++)
      if (!_entries[i].duplicate) i
  };

  bool _fill = false;

  void _setFill(bool v) => setState(() {
        _fill = v;
        for (var i = 0; i < _entries.length; i++) {
          if (_entries[i].duplicate) v ? _sel.add(i) : _sel.remove(i);
        }
      });

  void _toggleAll() => setState(
      () => toggleAllIn(_sel, Iterable.generate(_entries.length)));

  Future<void> _apply() async {
    final t = AppLocalizations.of(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final picked = [
      for (var i = 0; i < _entries.length; i++)
        if (_sel.contains(i)) _entries[i]
    ];
    await reportSaveErrors(context, () async {
      final r = await withProgressBar(
          context,
          AppLocalizations.of(context).importing,
          (p) => applySsiChanges(widget.db,
              insert: [
                for (final e in picked) if (!_fill || !e.duplicate) e.dive
              ],
              fill: [for (final e in picked) if (_fill && e.duplicate) e],
              onProgress: p));
      showImportedDives(nav);
      messenger.showSnackBar(SnackBar(
          content: Text(_fill
              ? t.importSsiDoneFilled(r.added, r.filled)
              : t.importSsiDone(r.added))));
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final dups = _entries.where((e) => e.duplicate).length;
    return ReviewListScaffold(
      title: t.importSsi,
      header: _fill
          ? t.importSsiHeaderFill(_entries.length - dups, dups)
          : t.importSsiHeader(_entries.length - dups, dups),
      option: dups == 0
          ? null
          : SwitchListTile(
              value: _fill,
              onChanged: _setFill,
              title: Text(t.importSsiFillExisting),
              subtitle: Text(t.importSsiFillExistingHint),
            ),
      unreadable: widget.unreadable,
      itemCount: _entries.length,
      itemBuilder: (context, i) {
        final d = _entries[i].dive;
        return ImportDiveTile(
          place: [d.site, d.country].nonNulls.join(', '),
          date: d.date,
          minutes: d.minutes,
          depth: d.depth,
          duplicate: _entries[i].duplicate,
          duplicateText: _fill ? t.importSsiWillFill : t.importSsiDuplicate,
          duplicateSelectable: true,
          selected: _sel.contains(i),
          onChanged: (v) => setState(() => v ? _sel.add(i) : _sel.remove(i)),
        );
      },
      allSelected: _sel.length == _entries.length,
      onToggleAll: _toggleAll,
      actionLabel: t.importDivesAction,
      selectedCount: _sel.length,
      onApply: _apply,
    );
  }
}
