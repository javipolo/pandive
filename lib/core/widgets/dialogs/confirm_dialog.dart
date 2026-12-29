/// Reusable confirmation dialog (Yes/No). Returns true if confirmed.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/widgets/dialogs/dialog_actions.dart';
import 'package:pandive/l10n/app_localizations.dart';

Future<bool> confirmDialog(
  BuildContext context,
  String message, {
  String? title,
  String? confirmLabel,
}) async {
  final t = AppLocalizations.of(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: title == null ? null : Text(title),
      content: Text(message),
      actions: dialogActions(context, confirmLabel ?? t.confirm, () => true),
    ),
  );
  return r ?? false;
}

/// Asks before deleting [name] (a buddy, a tag…).
Future<bool> confirmDelete(BuildContext context, String name) {
  final t = AppLocalizations.of(context);
  return confirmDialog(context, t.deleteNamedConfirm(name),
      confirmLabel: t.delete);
}

/// Asks before deleting the [count] rows ticked in a list.
Future<bool> confirmDeleteSelected(BuildContext context, int count) {
  final t = AppLocalizations.of(context);
  return confirmDialog(context, t.deleteConfirm(count), confirmLabel: t.delete);
}
