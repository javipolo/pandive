/// Dive editor: new dive (manual entry) or editing an existing one. Fields,
/// site, port, buddies, tags, dive type and cylinders.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/surface_interval.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/gas_consumption.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/widgets/save_action.dart';
import 'package:pandive/features/buddies/screens/buddy_picker_screen.dart';
import 'package:pandive/features/dives/logic/apply_dive_type.dart';
import 'package:pandive/features/dives/logic/offer_renumber.dart';
import 'package:pandive/features/tags/screens/tag_picker_screen.dart';
import 'package:pandive/features/dives/widgets/editor/buddies_picker_field.dart';
import 'package:pandive/features/dives/widgets/editor/dive_form.dart';
import 'package:pandive/features/dive_types/widgets/dive_type_picker_field.dart';
import 'package:pandive/features/dives/widgets/editor/site_picker_field.dart';
import 'package:pandive/features/tags/widgets/tags_picker_field.dart';
import 'package:pandive/features/dives/widgets/editor/tanks_editor.dart';
import 'package:pandive/features/ports/widgets/port_picker_field.dart';
import 'package:pandive/features/sites/screens/site_picker_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Returns (pop) the dive's ID if saved.
class DiveEditorScreen extends StatefulWidget {
  final DivemateDb db;
  final Dive? dive; // null = new
  const DiveEditorScreen({super.key, required this.db, this.dive});

  @override
  State<DiveEditorScreen> createState() => _DiveEditorScreenState();
}

class _DiveEditorScreenState extends State<DiveEditorScreen> {
  late final DiveFormControllers _c = DiveFormControllers(widget.dive);
  late final List<TankPreset> _presets = widget.db.listTankPresets();
  late DateTime _when;
  late int _rating;
  String? _typeName;
  DiveSite? _site;
  Port? _port;
  List<Buddy> _buddies = [];
  List<Tag> _tags = [];
  List<Cylinder> _tanks = [];
  bool _saving = false;
  // Weight and suits as repeated from an earlier dive; null if the user entered
  // them. While the form still has these, they follow the date and the type.
  DiveGear? _repeated;
  late final _suits = _db.usedSuits();
  late final _undersuits = _db.usedUndersuits();
  late final DiveDraft _initial; // to save only what changes

  DivemateDb get _db => widget.db;

  @override
  void initState() {
    super.initState();
    final d = widget.dive;
    _when = d?.date ?? DateTime.now();
    _rating = d?.rating ?? 0;
    if (d != null) {
      _typeName = d.diveType;
      _site = d.placeId != null ? _db.getSite(d.placeId!) : null;
      _port = _db.divePort(d.id);
      _buddies = _db.diveBuddies(d.id);
      _tags = _db.diveTags(d.id);
      _tanks = _db.diveTanks(d.id);
      if (d.gearRepeated) _repeated = d.gear;
    } else {
      _repeated = const DiveGear();
      _repeatGear();
    }
    _initial = _draft();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _gearRepeated => _repeated != null && _c.gear == _repeated;

  void _repeatGear() {
    if (!_gearRepeated) return;
    final gear = _db.gearToRepeat(_when,
        diveType: _typeName, except: widget.dive?.id);
    if (gear == null && widget.dive != null) return;
    _c.gear = _repeated = gear ?? const DiveGear();
  }

  DiveDraft _draft() => DiveDraft(
        when: _when,
        maxDepth: _c.maxDepth.number,
        avgDepth: _c.avgDepth.number,
        durationMin: _c.duration.number,
        waterTemp: _c.waterTemp.number,
        airTemp: _c.airTemp.number,
        gear: _c.gear,
        gearRepeated: _gearRepeated && !_repeated!.isEmpty,
        surfaceInterval: switch (parseSurfint(_c.surfaceInterval.text)) {
          final minutes? => formatSurfint(minutes),
          null => null,
        },
        comments: _c.comments.textOrNull,
        rating: _rating,
        diveType: _typeName,
        site: _site,
        port: _port,
        buddies: _buddies,
        tags: _tags,
        tanks: _tanks,
      );

  Future<T?> _push<T>(Widget screen) =>
      Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

  Future<void> _pickSite() async {
    final s = await _push<DiveSite>(SitePickerScreen(db: _db));
    if (s != null && mounted) setState(() => _site = s);
  }

  Future<void> _pickPort() async {
    final p = await pickPort(context, _db, selectedId: _port?.id);
    if (p != null && mounted) setState(() => _port = p);
  }

  Future<void> _pickBuddies() async {
    final r = await _push<List<Buddy>>(BuddyPickerScreen(
        db: _db, selectedIds: [for (final b in _buddies) b.id]));
    if (r != null && mounted) setState(() => _buddies = r);
  }

  Future<void> _pickTags() async {
    final r = await pickTags(context, _db, _tags);
    if (r != null && mounted) setState(() => _tags = r);
  }

  Future<void> _pickType() async {
    final chosen = await showDiveTypePicker(context, _db.listDiveTypes());
    if (chosen == null || !mounted) return;
    setState(() {
      _typeName = chosen.name;
      _tanks = applyDiveTypeTanks(_tanks, chosen.tanks,
          computerO2: widget.dive?.o2);
      _repeatGear();
    });
  }

  // Number of a new dive. With automatic numbering, the one it gets by date;
  // otherwise max + 1.
  int get _newNumber =>
      _db.autoNumber ? _db.numberForNewDive(_when) : _db.nextDiveNumber();

  Future<void> _save() async {
    setState(() => _saving = true);
    final dive = widget.dive;
    late final int id;
    final saved = await reportErrors(
        context,
        (t, e) => dive == null ? t.errorCreate('$e') : t.errorSave('$e'),
        () => id = _db.inTransaction(() {
              if (dive != null) {
                _db.updateDiveFromDraft(dive.id, _initial, _draft());
              }
              final id =
                  dive?.id ?? _db.createDive(_draft(), number: _newNumber);
              _db.autoRenumber();
              return id;
            }));
    if (!mounted) return;
    if (!saved) return setState(() => _saving = false);
    await reportSaveErrors(context, () => offerRenumber(context, _db, id));
    if (mounted) Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final number = widget.dive == null ? _newNumber : widget.dive!.number;
    return Scaffold(
      appBar: AppBar(
        title: Text(number == null
            ? t.editDive
            : widget.dive == null
                ? t.newDiveNumber(number)
                : t.editDiveNumber(number)),
        actions: [SaveAction(saving: _saving, onSave: _save)],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        children: [
          SitePickerField(
              site: _site,
              onTap: _pickSite,
              onClear: () => setState(() => _site = null)),
          PortPickerField(
              port: _port,
              placeholder: t.selectPortOptional,
              label: t.port,
              onTap: _pickPort,
              onClear: () => setState(() => _port = null)),
          BuddiesPickerField(buddies: _buddies, onTap: _pickBuddies),
          TagsPickerField(
              tags: _tags,
              inherited:
                  _db.inheritedTags(placeId: _site?.id, diveType: _typeName),
              onTap: _pickTags),
          DiveTypePickerField(
              typeName: _typeName,
              notes: _db.diveTypeNotes(_typeName),
              onTap: _pickType,
              onClear: () => setState(() => _typeName = null)),
          DiveForm(
            c: _c,
            when: _when,
            onWhen: (v) => setState(() {
              _when = v;
              if (widget.dive == null) _repeatGear();
            }),
            rating: _rating,
            onRating: (v) => setState(() => _rating = v),
            suits: _suits,
            undersuits: _undersuits,
          ),
          const SizedBox(height: 16),
          TanksEditor(
              tanks: _tanks,
              presets: _presets,
              rmv: computeRmv(_tanks,
                  divetimeMin: _c.duration.number,
                  avgDepthM: _c.avgDepth.number),
              onChanged: (list) => setState(() => _tanks = list)),
        ],
      ),
    );
  }
}
