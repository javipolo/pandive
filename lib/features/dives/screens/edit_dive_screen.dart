/// Full dive editing: fields, site, port, buddies, type, cylinders.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/sac.dart';
import 'package:pandive/core/widgets/save_action.dart';
import 'package:pandive/features/buddies/screens/buddy_picker_screen.dart';
import 'package:pandive/features/dives/logic/apply_dive_type.dart';
import 'package:pandive/features/dives/logic/renumber_after_save.dart';
import 'package:pandive/features/dives/screens/tag_picker_screen.dart';
import 'package:pandive/features/dives/widgets/dive_editor_form.dart';
import 'package:pandive/features/dives/widgets/dive_form.dart';
import 'package:pandive/features/dives/widgets/dive_type_picker_field.dart';
import 'package:pandive/features/ports/widgets/port_picker_field.dart';
import 'package:pandive/features/sites/screens/site_picker_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

class EditDiveScreen extends StatefulWidget {
  final DivemateDb db;
  final Dive dive;
  const EditDiveScreen({super.key, required this.db, required this.dive});

  @override
  State<EditDiveScreen> createState() => _EditDiveScreenState();
}

class _EditDiveScreenState extends State<EditDiveScreen> {
  late final DiveFormControllers _c = DiveFormControllers.fromDive(widget.dive);
  late DateTime _when = widget.dive.date ?? DateTime.now();
  late int _rating = widget.dive.rating ?? 0;
  late String? _typeName = widget.dive.diveType;
  DiveSite? _site;
  Port? _port;
  List<Buddy> _buddies = [];
  List<Tag> _tags = [];
  List<Cylinder> _tanks = [];
  late final List<TankPreset> _presets = widget.db.listTankPresets();
  bool _saving = false;
  // Old dives may have a place or buddies only as text, with nothing linked:
  // that text is only replaced if the user picks or clears something.
  bool _siteChanged = false;
  bool _buddiesChanged = false;
  @override
  void initState() {
    super.initState();
    final pid = widget.dive.placeId;
    _site = pid != null ? widget.db.getSite(pid) : null;
    _port = widget.db.portForDive(widget.dive.id);
    _buddies = widget.db.diveBuddies(widget.dive.id);
    _tags = widget.db.tagsForDive(widget.dive.id);
    _tanks = widget.db.cylinders(widget.dive.id);
  }
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }
  double? _d(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));
  String? _s(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();
  Future<void> _pickSite() async {
    final s = await Navigator.of(context).push<DiveSite>(
        MaterialPageRoute(builder: (_) => SitePickerScreen(db: widget.db)));
    if (s != null) _setSite(s);
  }
  void _setSite(DiveSite? site) => setState(() {
        _site = site;
        _siteChanged = true;
      });
  Future<void> _pickPort() async {
    final p = await pickPort(context, widget.db, selectedId: _port?.id);
    if (p != null) setState(() => _port = p);
  }
  Future<void> _pickBuddies() async {
    final r = await Navigator.of(context).push<List<Buddy>>(MaterialPageRoute(
        builder: (_) => BuddyPickerScreen(
            db: widget.db, selectedIds: [for (final b in _buddies) b.id])));
    if (r == null) return;
    setState(() {
      _buddies = r;
      _buddiesChanged = true;
    });
  }
  Future<void> _pickTags() async {
    final r = await Navigator.of(context).push<List<Tag>>(MaterialPageRoute(
        builder: (_) => TagPickerScreen(
            db: widget.db, selectedIds: [for (final t in _tags) t.id])));
    if (r != null) setState(() => _tags = r);
  }
  Future<void> _pickType() async {
    final chosen = await showDiveTypePicker(context, widget.db.listDiveTypes());
    if (chosen == null) return;
    setState(() {
      _typeName = chosen.name;
      _tanks = applyDiveTypeTanks(_tanks, chosen.tanks,
          computerO2: widget.dive.o2);
    });
  }
  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      String p(int v) => v.toString().padLeft(2, '0');
      widget.db.updateDive(widget.dive.id, {
        'Depth': _d(_c.maxDepth),
        'DepthAvg': _d(_c.avgDepth),
        'Divetime': _d(_c.duration),
        'Watertemp': _d(_c.waterTemp),
        'Airtemp': _d(_c.airTemp),
        'Weight': _d(_c.weight),
        'Surfint': _s(_c.surfaceInterval),
        'Comments': _s(_c.comments),
        'Rating': _rating,
        'Divetype': _typeName,
        'Divedate': '${_when.year}-${p(_when.month)}-${p(_when.day)}',
        'Entrytime': '${p(_when.hour)}:${p(_when.minute)}:00',
        if (_siteChanged) ...{
          'Place': _site?.name,
          'Country': _site?.country,
          'PlaceID': _site?.id,
        },
        if (_buddiesChanged) ...{
          'Buddy': _buddies.isEmpty ? null : _buddies.map((b) => b.name).join(', '),
          'BuddyIDs': _buddies.isEmpty ? null : _buddies.map((b) => b.id).join(','),
        },
      });
      widget.db.setDivePort(widget.dive.id, _port?.id);
      widget.db.setDiveTanks(widget.dive.id, _tanks);
      widget.db.setDiveTags(widget.dive.id, _tags);
      if (mounted) await renumberAfterSave(context, widget.db, widget.dive.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(AppLocalizations.of(context).errorSave('$e'))));
      }
    }
  }
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final sac = computeSac(_tanks,
        divetimeMin: _d(_c.duration), avgDepthM: _d(_c.avgDepth));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.dive.number != null
            ? t.editDiveNumber(widget.dive.number!)
            : t.editDive),
        actions: [SaveAction(saving: _saving, onSave: _save)],
      ),
      body: DiveEditorForm(
        c: _c,
        when: _when,
        onWhen: (v) => setState(() => _when = v),
        rating: _rating,
        onRating: (v) => setState(() => _rating = v),
        site: _site,
        onPickSite: _pickSite,
        onClearSite: () => _setSite(null),
        port: _port,
        onPickPort: _pickPort,
        onClearPort: () => setState(() => _port = null),
        buddies: _buddies,
        onPickBuddies: _pickBuddies,
        tags: _tags,
        inheritedTags:
            widget.db.inheritedTags(placeId: _site?.id, diveType: _typeName),
        onPickTags: _pickTags,
        diveTypeName: _typeName,
        onPickType: _pickType,
        onClearType: () => setState(() => _typeName = null),
        tanks: _tanks,
        presets: _presets,
        onTanksChanged: (list) => setState(() => _tanks = list),
        sac: sac,
      ),
    );
  }
}
