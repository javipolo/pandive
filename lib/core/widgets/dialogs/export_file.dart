/// The common end of every export: a notice while the file is made, then it is
/// shared (or saved, on Linux). Whatever fails is told.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Shares the file [build] makes; null if there was nothing to put in it.
Future<void> exportFile(BuildContext context, Future<File?> Function() build) =>
    reportErrors(context, (t, e) => t.exportFailed('$e'), () async {
      final t = AppLocalizations.of(context);
      final messenger = ScaffoldMessenger.of(context);
      final file = await withProgress(context, t.exporting, build);
      if (file == null) {
        messenger.showSnackBar(SnackBar(content: Text(t.nothingToExport)));
        return;
      }
      await shareOrSaveFile(file);
    });
