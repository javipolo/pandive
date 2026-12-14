/// "Export dive" of the detail: asks for the format (PDF, PDF with the profile
/// samples, CSV of the samples) and shares the file (or saves it, on Linux).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/widgets/progress_dialog.dart';
import 'package:pandive/features/dives/logic/dive_file_name.dart';
import 'package:pandive/features/dives/logic/export_dive_pdf.dart';
import 'package:pandive/features/dives/logic/profile_table.dart';
import 'package:pandive/features/dives/widgets/choice_sheet.dart';
import 'package:pandive/l10n/app_localizations.dart';

enum _Format { pdf, pdfData, csv }

/// Whether the export is offered (web: not yet, no files).
bool get canExportDive => !isWeb;

Future<void> exportDive(BuildContext context, DivemateDb db, Dive dive) async {
  final t = AppLocalizations.of(context);
  final profile = db.diveProfile(dive.id);
  // Without a profile there are no samples: the PDF is the only choice.
  if (profile == null || profile.isEmpty) {
    return exportDivePdf(context, db, dive);
  }
  final format = await showChoiceSheet(context, t.exportDive, [
    Choice(Icons.picture_as_pdf_outlined, 'PDF', _Format.pdf),
    Choice(Icons.table_chart_outlined, t.exportPdfData, _Format.pdfData,
        subtitle: t.exportPdfDataHint),
    Choice(Icons.table_rows_outlined, t.exportCsv, _Format.csv,
        subtitle: t.exportCsvHint),
  ]);
  if (format == null || !context.mounted) return;
  if (format != _Format.csv) {
    return exportDivePdf(context, db, dive,
        withData: format == _Format.pdfData);
  }
  final messenger = ScaffoldMessenger.of(context);
  final File file;
  try {
    file = await withProgress(context, t.exporting, () async {
      final csv = ProfileTable.of(profile, db.gasPerSample(dive.id),
              db.cylinders(dive.id), t)
          .toCsv(t.localeName);
      final dir = await getTemporaryDirectory();
      // With a BOM: without it Excel garbles the accents.
      return File('${dir.path}/${diveFileName(dive, 'csv')}')
          .writeAsString('﻿$csv', flush: true);
    });
  } catch (e) {
    debugPrint('dive csv: $e');
    messenger.showSnackBar(SnackBar(content: Text(t.exportCsvFailed)));
    return;
  }
  await shareOrSaveFile(file);
}
