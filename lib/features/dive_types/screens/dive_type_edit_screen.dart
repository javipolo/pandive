/// Create/edit a dive type: name + cylinder template (litres+material)
/// added automatically when the type is picked on a dive + tags that the
/// dives of this type inherit.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/labeled_field.dart';
import 'package:pandive/core/widgets/save_action.dart';
import 'package:pandive/features/dives/screens/tag_picker_screen.dart';
import 'package:pandive/features/dives/widgets/tags_picker_field.dart';
import 'package:pandive/features/dives/widgets/tank_edit_sheet.dart';
import 'package:pandive/l10n/app_localizations.dart';

class DiveTypeEditScreen extends StatefulWidget {
  final DivemateDb db;
  final DiveType? type;
  const DiveTypeEditScreen({super.key, required this.db, this.type});

  @override
  State<DiveTypeEditScreen> createState() => _DiveTypeEditScreenState();
}

class _DiveTypeEditScreenState extends State<DiveTypeEditScreen> {
  late final _name = TextEditingController(text: widget.type?.name ?? '');
  late final List<Cylinder> _tanks = [...?widget.type?.tanks];
  late List<Tag> _tags = [...?widget.type?.tags];
  late final _presets = widget.db.listTankPresets();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _addTank() async {
    final c = await showTankEditSheet(context, presets: _presets, template: true);
    if (c != null) setState(() => _tanks.add(c));
  }

  Future<void> _pickTags() async {
    final r = await Navigator.of(context).push<List<Tag>>(MaterialPageRoute(
        builder: (_) => TagPickerScreen(
            db: widget.db, selectedIds: [for (final t in _tags) t.id])));
    if (r != null) setState(() => _tags = r);
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context).nameRequired)));
      return;
    }
    if (widget.type == null) {
      widget.db.addDiveType(name, _tanks, tags: _tags);
    } else {
      widget.db.updateDiveType(widget.type!.id, name, _tanks, tags: _tags);
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.type == null ? t.newDiveType : t.diveType),
        actions: [SaveAction(saving: false, onSave: _save)],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        children: [
          LabeledField(controller: _name, label: t.name),
          const SizedBox(height: 8),
          TagsPickerField(tags: _tags, onTap: _pickTags),
          const SizedBox(height: 16),
          Text(t.tanks, style: Theme.of(context).textTheme.titleMedium),
          for (var i = 0; i < _tanks.length; i++)
            Card(
              child: ListTile(
                leading: const Icon(Icons.propane_tank_outlined),
                title: Text(_tanks[i].name ?? t.tankN(i + 1)),
                subtitle: Text(
                    '${_tanks[i].size?.toStringAsFixed(1) ?? '—'} L · '
                    '${_tanks[i].material == TankMaterial.steel ? t.steel : t.aluminium}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _tanks.removeAt(i)),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addTank,
              icon: const Icon(Icons.add),
              label: Text(t.addTank),
            ),
          ),
        ],
      ),
    );
  }
}
