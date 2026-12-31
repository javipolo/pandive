/// Runs [task] telling the user if it fails (a snackbar with [message]), so a
/// tool never ends in silence.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

/// Returns whether it went well.
Future<bool> reportErrors(
    BuildContext context,
    String Function(AppLocalizations t, Object error) message,
    FutureOr<void> Function() task) async {
  final t = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await task();
    return true;
  } catch (e, s) {
    debugPrint('$e\n$s');
    messenger.showSnackBar(SnackBar(content: Text(message(t, e))));
    return false;
  }
}

/// [reportErrors] for what writes to the logbook.
Future<bool> reportSaveErrors(
        BuildContext context, FutureOr<void> Function() write) =>
    reportErrors(context, (t, e) => t.errorSave('$e'), write);
