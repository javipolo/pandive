/// "Also export the profiles" checkbox of the export dialogs.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

class ExportProfilesTile extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const ExportProfilesTile(
      {super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: value,
        onChanged: (v) => onChanged(v ?? false),
        title: Text(AppLocalizations.of(context).exportWithProfiles),
      );
}
