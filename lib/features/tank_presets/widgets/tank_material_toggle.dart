/// Aluminium or steel.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/l10n/app_localizations.dart';

class TankMaterialToggle extends StatelessWidget {
  final TankMaterial value;
  final ValueChanged<TankMaterial> onChanged;
  const TankMaterialToggle(
      {super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return SegmentedButton<TankMaterial>(
      segments: [
        ButtonSegment(value: TankMaterial.aluminium, label: Text(t.aluminium)),
        ButtonSegment(value: TankMaterial.steel, label: Text(t.steel)),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}
