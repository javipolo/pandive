/// Buttons of a dialog that asks for something: Cancel, which closes it without
/// a result, and the one that goes ahead.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

/// [context] is the dialog's own; [result] is read when [label] is tapped.
List<Widget> dialogActions<T>(
        BuildContext context, String label, T Function() result) =>
    [
      TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context).cancel)),
      FilledButton(
          onPressed: () => Navigator.pop(context, result()),
          child: Text(label)),
    ];
