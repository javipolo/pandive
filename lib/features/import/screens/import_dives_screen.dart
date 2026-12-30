/// Choose which dives of a file (another .ddb, Subsurface, UDDF) to import.
/// Green = new (ticked by default); amber = same time as one already in the
/// logbook (ignored).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/import/dive_import_row.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/widgets/review_list_scaffold.dart';
import 'package:pandive/features/import/widgets/import_dive_tile.dart';
import 'package:pandive/l10n/app_localizations.dart';

class ImportDivesScreen extends StatefulWidget {
  final List<DiveImportRow> rows;
  final int unreadable; // dives of the file left out

  /// Imports the ticked ones (their keys) and leaves the screen.
  final Future<void> Function(BuildContext context, Set<int> keys) onImport;
  const ImportDivesScreen(
      {super.key,
      required this.rows,
      this.unreadable = 0,
      required this.onImport});

  @override
  State<ImportDivesScreen> createState() => _ImportDivesScreenState();
}

class _ImportDivesScreenState extends State<ImportDivesScreen> {
  late final Set<int> _new = {
    for (final r in widget.rows) if (!r.duplicate) r.key
  };
  late final Set<int> _sel = {..._new};

  bool get _allSelected => _sel.length == _new.length;

  void _toggleAll() =>
      setState(() => _allSelected ? _sel.clear() : _sel.addAll(_new));

  Future<void> _apply() async {
    final t = AppLocalizations.of(context);
    if (!await confirmDialog(context, t.importDivesConfirm(_sel.length),
        confirmLabel: t.importDivesAction)) {
      return;
    }
    if (!mounted) return;
    await reportErrors(context, (t, e) => t.errorSave('$e'),
        () => widget.onImport(context, _sel));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ReviewListScaffold(
      title: t.importDivesAction,
      header:
          t.importDivesHeader(_new.length, widget.rows.length - _new.length),
      unreadable: widget.unreadable,
      itemCount: widget.rows.length,
      itemBuilder: (context, i) {
        final r = widget.rows[i];
        return ImportDiveTile(
          place: [r.place, r.country]
              .nonNulls
              .where((x) => x.isNotEmpty)
              .join(', '),
          date: r.when,
          minutes: r.minutes,
          depth: r.maxDepth,
          duplicate: r.duplicate,
          duplicateText: t.importDiveDuplicate,
          selected: _sel.contains(r.key),
          onChanged: (v) =>
              setState(() => v ? _sel.add(r.key) : _sel.remove(r.key)),
        );
      },
      allSelected: _allSelected,
      onToggleAll: _new.isEmpty ? null : _toggleAll,
      actionLabel: t.importDivesAction,
      selectedCount: _sel.length,
      onApply: _apply,
    );
  }
}
