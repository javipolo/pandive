/// Tags tab: list, create, rename, delete (single or
/// in batch), view dives.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/text/collate.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/dialogs/confirm_dialog.dart';
import 'package:pandive/core/widgets/dialogs/name_dialog.dart';
import 'package:pandive/core/widgets/multi_select.dart';
import 'package:pandive/core/widgets/rename_delete_menu.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/widgets/selection_bar.dart';
import 'package:pandive/features/dives/screens/filtered_dives_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

class TagsTab extends StatefulWidget {
  final DivemateDb db;
  final Settings settings;
  final String query;
  const TagsTab(
      {super.key, required this.db, required this.settings, this.query = ''});

  @override
  State<TagsTab> createState() => _TagsTabState();
}

class _TagsTabState extends State<TagsTab>
    with MultiSelect {
  late List<Tag> _tags = widget.db.listTags();

  void _reload() => setState(() => _tags = widget.db.listTags());

  Future<void> _deleteSel() async {
    if (!await confirmDeleteSelected(context, selected.length)) return;
    if (!mounted) return;
    await reportSaveErrors(context, () {
      widget.db.inTransaction(() => selected.forEach(widget.db.deleteTag));
      clearSelection();
      _reload();
    });
  }

  Future<void> _edit({Tag? tag}) async {
    final t = AppLocalizations.of(context);
    final name = await nameDialog(context, tag == null ? t.newTag : t.rename,
        initial: tag?.name ?? '', confirmLabel: tag == null ? t.create : t.save);
    if (name == null || name.isEmpty || !mounted) return;
    await reportSaveErrors(context, () {
      if (tag == null) {
        widget.db.findOrCreateTag(name);
      } else {
        widget.db.renameTag(tag.id, name);
      }
      _reload();
    });
  }

  Future<void> _delete(Tag tag) async {
    if (!await confirmDelete(context, tag.name) || !mounted) return;
    await reportSaveErrors(context, () {
      widget.db.deleteTag(tag.id);
      _reload();
    });
  }

  void _openDives(Tag tag) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => FilteredDivesScreen(
        db: widget.db,
        settings: widget.settings,
        title: tag.name,
        loader: () => widget.db.listDivesByTag(tag.id),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final q = widget.query.trim();
    final shown = q.isEmpty
        ? _tags
        : _tags.where((e) => foldContains(e.name, q)).toList();
    return Scaffold(
      floatingActionButton: selecting
          ? null
          : FloatingActionButton(
              onPressed: () => _edit(),
              child: const Icon(Icons.add),
            ),
      body: Column(children: [
        if (selecting)
          SelectionBar(count: selected.length, onClose: clearSelection, actions: [
            IconButton(
              tooltip: t.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _deleteSel,
            ),
          ]),
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text(t.noTags))
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 88), // room for the FAB
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) => _tile(shown[i]),
                ),
        ),
      ]),
    );
  }

  Widget _tile(Tag tag) {
    final isSelected = selected.contains(tag.id);
    return ListTile(
      selected: isSelected,
      leading: Icon(isSelected ? Icons.check_circle : Icons.label_outline),
      title: Text(tag.name),
      onLongPress: () => startSelecting(tag.id),
      onTap: selecting ? () => toggleSelected(tag.id) : () => _openDives(tag),
      trailing: selecting
          ? null
          : RenameDeleteMenu(
              onRename: () => _edit(tag: tag), onDelete: () => _delete(tag)),
    );
  }
}
