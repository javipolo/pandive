/// Create or edit a dive site: its names (site, country, body of water,
/// region), position (typed or picked on the map), tags and notes.
library;

import 'package:material_ui/material_ui.dart';

import 'package:latlong2/latlong.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/geo/coords.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/labeled_field.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/widgets/save_action.dart';
import 'package:pandive/features/tags/screens/tag_picker_screen.dart';
import 'package:pandive/features/tags/widgets/tags_picker_field.dart';
import 'package:pandive/core/widgets/map/map_picker_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

class SiteEditScreen extends StatefulWidget {
  final DivemateDb db;
  final DiveSite? site;
  const SiteEditScreen({super.key, required this.db, this.site});

  @override
  State<SiteEditScreen> createState() => _SiteEditScreenState();
}

class _SiteEditScreenState extends State<SiteEditScreen> {
  late final _name = TextEditingController(text: widget.site?.name ?? '');
  late final _country = TextEditingController(text: widget.site?.country ?? '');
  late final _water = TextEditingController(text: widget.site?.waterName ?? '');
  late final _region = TextEditingController(text: widget.site?.region ?? '');
  late final _lat =
      TextEditingController(text: widget.site?.lat?.toString() ?? '');
  late final _lon =
      TextEditingController(text: widget.site?.lon?.toString() ?? '');
  late final _notes = TextEditingController(text: widget.site?.notes ?? '');
  late List<Tag> _tags =
      widget.site == null ? [] : widget.db.siteTags(widget.site!.id);

  @override
  void dispose() {
    for (final c in [_name, _country, _water, _region, _lat, _lon, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _s(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _pickTags() async {
    final r = await pickTags(context, widget.db, _tags);
    if (r != null && mounted) setState(() => _tags = r);
  }

  Future<void> _save() async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (_s(_name) == null) {
      messenger.showSnackBar(SnackBar(content: Text(t.nameRequired)));
      return;
    }
    final lat = parseLat(_lat.text), lon = parseLon(_lon.text);
    // Not readable as a coordinate: say so instead of saving it as empty.
    if ((lat == null && _s(_lat) != null) || (lon == null && _s(_lon) != null)) {
      messenger.showSnackBar(SnackBar(content: Text(t.invalidCoordinates)));
      return;
    }
    final draft = SiteDraft(
      name: _s(_name),
      country: _s(_country),
      waterName: _s(_water),
      region: _s(_region),
      lat: lat,
      lon: lon,
      notes: _s(_notes),
    );
    await reportSaveErrors(context, () async {
      widget.db.inTransaction(() {
        final int id;
        if (widget.site case final site?) {
          widget.db.updateSite(site.id, draft);
          id = site.id;
        } else {
          id = widget.db.createSite(draft);
        }
        widget.db.setSiteTags(id, [for (final t in _tags) t.id]);
      });
      Navigator.of(context).pop(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final site = widget.site;
    return Scaffold(
      appBar: AppBar(
        title: Text(site == null ? t.newSite : t.editSite),
        actions: [SaveAction(saving: false, onSave: _save)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LabeledField(controller: _name, label: t.fieldSite),
          LabeledField(controller: _country, label: t.fieldCountry),
          LabeledField(controller: _water, label: t.fieldStretchOfWater),
          LabeledField(controller: _region, label: t.fieldRegion),
          Row(
            children: [
              Expanded(
                  child: LabeledField(
                      controller: _lat,
                      label: t.latitude,
                      number: true,
                      signed: true)),
              const SizedBox(width: 12),
              Expanded(
                  child: LabeledField(
                      controller: _lon,
                      label: t.longitude,
                      number: true,
                      signed: true)),
            ],
          ),
          OutlinedButton.icon(
            onPressed: _pickLocation,
            icon: const Icon(Icons.map_outlined),
            label: Text(t.pickOnMap),
          ),
          const SizedBox(height: 8),
          TagsPickerField(tags: _tags, onTap: _pickTags),
          LabeledField(controller: _notes, label: t.fieldNotes, maxLines: 4),
        ],
      ),
    );
  }

  Future<void> _pickLocation() async {
    final lat = parseLat(_lat.text), lon = parseLon(_lon.text);
    final initial = (lat != null && lon != null) ? LatLng(lat, lon) : null;
    final picked = await pickLocation(context, initial);
    if (picked != null) {
      _lat.text = picked.latitude.toStringAsFixed(6);
      _lon.text = picked.longitude.toStringAsFixed(6);
    }
  }
}
