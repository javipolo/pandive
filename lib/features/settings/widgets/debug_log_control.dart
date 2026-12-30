/// Dive computer debug log: on/off and, on Android, sending the saved file.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/dive_computer.dart';
import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/l10n/app_localizations.dart';

class DebugLogControl extends StatelessWidget {
  final Settings settings;
  const DebugLogControl({super.key, required this.settings});

  Future<void> _send(BuildContext context) =>
      reportErrors(context, (t, e) => t.exportFailed('$e'), () async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final path = await DiveComputerService().debugLogPath();
    if (path == null) {
      messenger.showSnackBar(SnackBar(content: Text(t.dcDebugLogEmpty)));
      return;
    }
    await shareOrSaveFile(File(path));
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.bug_report_outlined),
          title: Text(t.dcDebugLog),
          subtitle: Text(t.dcDebugLogHint),
          value: settings.dcDebugLog,
          onChanged: settings.setDcDebugLog,
        ),
        if (isAndroid && settings.dcDebugLog)
          ListTile(
            leading: const Icon(Icons.share),
            title: Text(t.dcDebugLogSend),
            subtitle: Text(t.dcDebugLogSendHint),
            onTap: () => _send(context),
          ),
      ],
    );
  }
}
