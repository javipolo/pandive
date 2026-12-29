/// Runs [task] telling the user if it fails (a snackbar with [message]), so a
/// tool never ends in silence.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

Future<void> reportErrors(
    BuildContext context,
    String Function(AppLocalizations t, Object error) message,
    Future<void> Function() task) async {
  final t = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await task();
  } catch (e, s) {
    debugPrint('$e\n$s');
    messenger.showSnackBar(SnackBar(content: Text(message(t, e))));
  }
}
