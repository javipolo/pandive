/// Multiple tag selection: pick existing ones or create new ones.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/dialogs/name_dialog.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Opens the picker with [current] ticked. The new choice, or null if cancelled.
Future<List<Tag>?> pickTags(
        BuildContext context, DivemateDb db, List<Tag> current) =>
    Navigator.of(context).push<List<Tag>>(MaterialPageRoute(
        builder: (_) => TagPickerScreen(
            db: db, selectedIds: [for (final t in current) t.id])));

class TagPickerScreen extends StatefulWidget {
  final DivemateDb db;
  final List<int> selectedIds;
  const TagPickerScreen({super.key, required this.db, this.selectedIds = const []});

  @override
  State<TagPickerScreen> createState() => _TagPickerScreenState();
}

class _TagPickerScreenState extends State<TagPickerScreen> {
  late List<Tag> _tags = widget.db.listTags();
  late final Set<int> _sel = {...widget.selectedIds};

  Future<void> _create() async {
    final t = AppLocalizations.of(context);
    final name = await nameDialog(context, t.newTag, confirmLabel: t.create);
    if (name == null || name.isEmpty) return;
    final id = widget.db.findOrCreateTag(name);
    setState(() {
      _tags = widget.db.listTags();
      _sel.add(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.selectTags), actions: [
        TextButton(
          onPressed: () => Navigator.pop(
              context, [for (final tag in _tags) if (_sel.contains(tag.id)) tag]),
          child: Text(t.confirm),
        ),
      ]),
      floatingActionButton: FloatingActionButton(
        onPressed: _create,
        child: const Icon(Icons.add),
      ),
      body: _tags.isEmpty
          ? Center(child: Text(t.noTags))
          : ListView(
              children: [
                for (final tag in _tags)
                  CheckboxListTile(
                    value: _sel.contains(tag.id),
                    title: Text(tag.name),
                    onChanged: (v) => setState(() =>
                        v == true ? _sel.add(tag.id) : _sel.remove(tag.id)),
                  ),
              ],
            ),
    );
  }
}
