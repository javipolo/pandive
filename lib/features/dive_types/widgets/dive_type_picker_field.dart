/// "Dive type" picker field. When one is picked, the form adds its
/// template cylinders. Shows a sheet with the configured types, and the notes
/// of the picked one.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/dialogs/choice_sheet.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// [d] as an option of a sheet, with its template cylinders underneath.
Choice<T> diveTypeChoice<T>(DiveType d, T value) =>
    Choice(Icons.scuba_diving, d.name, value,
        subtitle: d.tanks.isEmpty
            ? null
            : d.tanks
                .map((c) => '${c.size?.toStringAsFixed(1) ?? '—'} L')
                .join(' + '));

Future<DiveType?> showDiveTypePicker(
        BuildContext context, List<DiveType> types) =>
    showChoiceSheet(context, [for (final d in types) diveTypeChoice(d, d)],
        emptyText: AppLocalizations.of(context).noDiveTypes);

class DiveTypePickerField extends StatelessWidget {
  final String? typeName;
  final String? notes; // of the picked type
  final VoidCallback onTap;
  final VoidCallback onClear;

  const DiveTypePickerField({
    super.key,
    required this.typeName,
    this.notes,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.scuba_diving),
        title: Text(typeName ?? t.diveType),
        subtitle: notes == null ? null : Text(notes!),
        trailing: typeName == null
            ? const Icon(Icons.chevron_right)
            : IconButton(icon: const Icon(Icons.clear), onPressed: onClear),
        onTap: onTap,
      ),
    );
  }
}
