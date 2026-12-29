/// Sheet to create/edit a cylinder type: name, litres and material.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/text/decimal.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/labeled_field.dart';
import 'package:pandive/l10n/app_localizations.dart';

typedef TankPresetData = ({String name, double litres, TankMaterial material});

Future<TankPresetData?> showTankPresetSheet(BuildContext context,
    {TankPreset? initial}) {
  return showModalBottomSheet<TankPresetData>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _Sheet(initial: initial),
    ),
  );
}

class _Sheet extends StatefulWidget {
  final TankPreset? initial;
  const _Sheet({this.initial});
  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _litres = TextEditingController(
      text: widget.initial == null ? '' : '${widget.initial!.litres}');
  late TankMaterial _material =
      widget.initial?.material ?? TankMaterial.aluminium;

  @override
  void dispose() {
    _name.dispose();
    _litres.dispose();
    super.dispose();
  }

  /// Saves; null (button off) while the name or the litres are missing.
  VoidCallback? get _save {
    final name = _name.text.trim();
    final litres = parseDecimal(_litres.text) ?? 0;
    if (name.isEmpty || litres <= 0) return null;
    return () => Navigator.pop(
        context, (name: name, litres: litres, material: _material));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      shrinkWrap: true,
      children: [
        LabeledField(controller: _name, label: t.name),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: LabeledField(
                  controller: _litres, label: t.liters, number: true)),
          const SizedBox(width: 12),
          Expanded(
            child: SegmentedButton<TankMaterial>(
              segments: [
                ButtonSegment(
                    value: TankMaterial.aluminium, label: Text(t.aluminium)),
                ButtonSegment(value: TankMaterial.steel, label: Text(t.steel)),
              ],
              selected: {_material},
              onSelectionChanged: (s) => setState(() => _material = s.first),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: Listenable.merge([_name, _litres]),
          builder: (_, _) =>
              FilledButton(onPressed: _save, child: Text(t.save)),
        ),
      ],
    );
  }
}
