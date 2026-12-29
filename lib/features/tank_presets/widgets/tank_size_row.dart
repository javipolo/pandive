/// Litres and material (aluminium or steel) of a cylinder.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/labeled_field.dart';
import 'package:pandive/l10n/app_localizations.dart';

class TankSizeRow extends StatelessWidget {
  final TextEditingController litres;
  final TankMaterial material;
  final ValueChanged<TankMaterial> onMaterial;
  const TankSizeRow(
      {super.key,
      required this.litres,
      required this.material,
      required this.onMaterial});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Row(children: [
      Expanded(
          child: LabeledField(
              controller: litres, label: t.liters, number: true)),
      const SizedBox(width: 12),
      Expanded(
        child: SegmentedButton<TankMaterial>(
          segments: [
            ButtonSegment(
                value: TankMaterial.aluminium, label: Text(t.aluminium)),
            ButtonSegment(value: TankMaterial.steel, label: Text(t.steel)),
          ],
          selected: {material},
          onSelectionChanged: (s) => onMaterial(s.first),
        ),
      ),
    ]);
  }
}
