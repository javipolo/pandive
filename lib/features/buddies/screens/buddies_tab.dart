/// Buddies tab: list, add, rename, delete (single or in
/// batch), see their dives.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:pandive/features/dives/screens/filtered_dives_screen.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/text/collate.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/widgets/dialogs/name_dialog.dart';
import 'package:pandive/core/widgets/scroll_helpers.dart';
import 'package:pandive/core/widgets/multi_select.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/widgets/selection_bar.dart';
import 'package:pandive/features/buddies/logic/buddy_sort.dart';
import 'package:pandive/features/buddies/logic/merge_buddies_action.dart';
import 'package:pandive/features/buddies/widgets/buddy_tile.dart';
import 'package:pandive/features/buddies/widgets/buddy_sort_menu.dart';
import 'package:pandive/l10n/app_localizations.dart';

class BuddiesTab extends StatefulWidget {
  final DivemateDb db;
  final Settings settings;
  final String query;
  const BuddiesTab(
      {super.key,
      required this.db,
      required this.settings,
      this.query = ''});

  @override
  State<BuddiesTab> createState() => _BuddiesTabState();
}

class _BuddiesTabState extends State<BuddiesTab>
    with MultiSelect {
  // Order and "old ones" section preference, remembered during the session.
  static BuddySort _lastSort = BuddySort.name;
  static bool _lastShowStale = true;

  late List<Buddy> _buddies = widget.db.listBuddies();
  BuddySort _sort = _lastSort;
  bool _showStale = _lastShowStale; // group those >2 years old in a section
  bool _staleOpen = false; // ">2 years ago" section (collapsed by default)
  int? _highlightId; // newly added buddy, to highlight/scroll to
  final _hlKey = GlobalKey();
  Timer? _hlTimer;

  @override
  void dispose() {
    _hlTimer?.cancel();
    super.dispose();
  }

  void _reload() => setState(() => _buddies = widget.db.listBuddies());

  void _flash(int id) {
    setState(() => _highlightId = id);
    scrollToHighlight(_hlKey);
    _hlTimer?.cancel();
    _hlTimer = Timer(const Duration(seconds: 3),
        () => mounted ? setState(() => _highlightId = null) : null);
  }
  Future<void> _deleteSel() async {
    if (!await confirmDeleteSelected(context, selected.length)) return;
    if (!mounted) return;
    await reportSaveErrors(context, () {
      widget.db.inTransaction(() => selected.forEach(widget.db.deleteBuddy));
      clearSelection();
      _reload();
    });
  }

  Future<void> _mergeSel() async {
    final sel = _buddies.where((b) => selected.contains(b.id)).toList();
    if (await runMergeBuddies(context, widget.db, sel)) {
      clearSelection();
      _reload();
    }
  }

  Future<void> _add() async {
    final name = await nameDialog(context, AppLocalizations.of(context).newBuddy);
    if (name == null || name.isEmpty || !mounted) return;
    await reportSaveErrors(context, () {
      final id = widget.db.findOrCreateBuddy(name);
      _reload();
      _flash(id);
    });
  }

  Future<void> _rename(Buddy b) async {
    final name = await nameDialog(context, AppLocalizations.of(context).rename,
        initial: b.name);
    if (name == null || name.isEmpty || !mounted) return;
    await reportSaveErrors(context, () {
      widget.db.renameBuddy(b.id, name);
      _reload();
    });
  }

  Future<void> _openDives(Buddy b) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => FilteredDivesScreen(
        db: widget.db,
        settings: widget.settings,
        title: AppLocalizations.of(context).divesWith(b.name),
        loader: () => widget.db.listDivesByBuddy(b.id),
      ),
    ));
    if (mounted) _reload(); // dives may have been edited or deleted there
  }

  Future<void> _delete(Buddy b) async {
    if (!await confirmDelete(context, b.name) || !mounted) return;
    await reportSaveErrors(context, () {
      widget.db.deleteBuddy(b.id);
      _reload();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final q = widget.query.trim();
    final shown = q.isEmpty
        ? [..._buddies]
        : _buddies.where((b) => foldContains(b.name, q)).toList();
    sortBuddiesBy(shown, _sort);

    // When searching (or with the section off): flat list. Otherwise: those who
    // haven't dived with you for >2 years go to a collapsed section at the end.
    final now = DateTime.now();
    final cutoff = DateTime(now.year - 2, now.month, now.day);
    bool isStale(Buddy b) =>
        _showStale &&
        q.isEmpty &&
        b.lastDive != null &&
        b.lastDive!.isBefore(cutoff);
    final main = [for (final b in shown) if (!isStale(b)) b];
    final stale = [for (final b in shown) if (isStale(b)) b];

    final rows = <Widget>[
      for (final b in main) ...[_tile(b), const Divider(height: 1)],
      if (stale.isNotEmpty) _staleHeader(t, stale.length),
      if (stale.isNotEmpty && _staleOpen)
        for (final b in stale) ...[_tile(b), const Divider(height: 1)],
    ];

    return Scaffold(
      floatingActionButton: selecting
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.person_add),
              label: Text(t.addBuddy),
            ),
      body: Column(children: [
        if (selecting)
          SelectionBar(count: selected.length, onClose: clearSelection, actions: [
            if (selected.length >= 2)
              IconButton(
                tooltip: t.mergeBuddies,
                icon: const Icon(Icons.merge_type),
                onPressed: _mergeSel,
              ),
            IconButton(
              tooltip: t.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _deleteSel,
            ),
          ]),
        if (!selecting) _controls(t),
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text(t.noBuddies))
              : ListView(
                  padding: const EdgeInsets.only(bottom: 88), // room for the FAB
                  children: rows,
                ),
        ),
      ]),
    );
  }

  Widget _controls(AppLocalizations t) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        child: Row(children: [
          FilterChip(
            label: Text(t.olderBuddies),
            selected: _showStale,
            onSelected: (v) => setState(() => _showStale = _lastShowStale = v),
          ),
          const Spacer(),
          BuddySortMenu(
            value: _sort,
            onSelected: (v) => setState(() => _sort = _lastSort = v),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.sort, size: 20),
                const SizedBox(width: 6),
                Text(buddySortLabel(t, _sort)),
                const Icon(Icons.arrow_drop_down),
              ]),
            ),
          ),
        ]),
      );

  Widget _staleHeader(AppLocalizations t, int n) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      tileColor: cs.primaryContainer,
      title: Text(t.staleBuddies(n),
          style: TextStyle(
              fontWeight: FontWeight.bold, color: cs.onPrimaryContainer)),
      trailing: Icon(_staleOpen ? Icons.expand_less : Icons.expand_more,
          color: cs.onPrimaryContainer),
      onTap: () => setState(() => _staleOpen = !_staleOpen),
    );
  }

  Widget _tile(Buddy b) {
    final tile = BuddyTile(
      buddy: b,
      selected: selected.contains(b.id),
      selectMode: selecting,
      onOpen: () => _openDives(b),
      onToggle: () => toggleSelected(b.id),
      onLongPress: () => startSelecting(b.id),
      onRename: () => _rename(b),
      onDelete: () => _delete(b),
    );
    if (b.id != _highlightId) return tile;
    return Material(
      key: _hlKey,
      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.6),
      child: tile,
    );
  }
}
