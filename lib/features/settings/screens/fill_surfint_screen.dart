/// Review before filling surface intervals: the dives that have none, each
/// with the value it will get. Ticked, except in amber the ones where a dive
/// has no real time (the value is a guess); untick to leave a dive as is.
library;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/widgets/import_progress.dart';
import 'package:pandive/core/widgets/progress_dialog.dart';
import 'package:pandive/features/dives/logic/surface_interval.dart';
import 'package:pandive/features/settings/logic/surfint_fill.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Plans (with a "working" notice) and opens the review list, or says there
/// is nothing to fill.
Future<void> openFillSurfint(BuildContext context, DivemateDb db) async {
  final t = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  final entries =
      await withProgress(context, t.working, () async => planSurfintFill(db));
  if (entries.isEmpty) {
    messenger.showSnackBar(SnackBar(content: Text(t.fillSurfintNone)));
    return;
  }
  await nav.push(MaterialPageRoute(
      builder: (_) => FillSurfintScreen(db: db, entries: entries)));
}

class FillSurfintScreen extends StatefulWidget {
  final DivemateDb db;
  final List<SurfintFillEntry> entries;
  const FillSurfintScreen({super.key, required this.db, required this.entries});

  @override
  State<FillSurfintScreen> createState() => _FillSurfintScreenState();
}

class _FillSurfintScreenState extends State<FillSurfintScreen> {
  List<SurfintFillEntry> get _entries => widget.entries;
  late final Set<int> _sel = {
    for (final e in _entries)
      if (!e.approx) e.dive.id
  };

  void _toggleAll() => setState(() {
        if (_sel.length == _entries.length) {
          _sel.clear();
        } else {
          _sel.addAll([for (final e in _entries) e.dive.id]);
        }
      });

  Future<void> _apply() async {
    final t = AppLocalizations.of(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final picked = [for (final e in _entries) if (_sel.contains(e.dive.id)) e];
    final n = await withProgressBar(context, title: t.working,
        (p) => applySurfintFill(widget.db, picked, onProgress: p));
    bumpDataRevision();
    nav.pop();
    messenger.showSnackBar(SnackBar(content: Text(t.fillSurfintResult(n))));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final fmt = DateFormat('dd/MM/yyyy HH:mm', locale);
    final allSel = _sel.length == _entries.length;
    final approx = _entries.where((e) => e.approx).length;
    final amber = Colors.amber.shade800;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.fillSurfint),
        actions: [
          IconButton(
            tooltip: allSel ? t.deselectAll : t.selectAll,
            icon: Icon(allSel ? Icons.deselect : Icons.select_all),
            onPressed: _toggleAll,
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
              [
                t.fillSurfintHeader(_entries.length),
                if (approx > 0) t.fillSurfintApproxHint(approx),
              ].join('\n\n'),
              style: Theme.of(context).textTheme.bodyMedium),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _entries.length,
            itemBuilder: (context, i) {
              final e = _entries[i];
              final d = e.dive;
              final title = [
                if (d.number != null) '#${d.number}',
                if (d.date != null) fmt.format(d.date!),
              ].join('  ');
              return CheckboxListTile(
                controlAffinity: ListTileControlAffinity.leading,
                value: _sel.contains(d.id),
                onChanged: (v) => setState(() =>
                    v == true ? _sel.add(d.id) : _sel.remove(d.id)),
                title: Text(title),
                subtitle: Text(
                    e.approx
                        ? '${d.place ?? '—'}\n${t.fillSurfintApprox}'
                        : d.place ?? '—',
                    maxLines: e.approx ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: e.approx ? TextStyle(color: amber) : null),
                secondary: Text(formatInterval(e.minutes),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: e.approx ? amber : null)),
              );
            },
          ),
        ),
      ]),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(
            12, 8, 12, 16 + MediaQuery.paddingOf(context).bottom),
        child: FilledButton.icon(
          onPressed: _sel.isEmpty ? null : _apply,
          icon: const Icon(Icons.timer_outlined),
          label: Text('${t.fillSurfintAction} (${_sel.length})'),
        ),
      ),
    );
  }
}
