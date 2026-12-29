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
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/features/dives/logic/export/dive_file_name.dart';
import 'package:pandive/features/dives/logic/export/export_dive_pdf.dart';
import 'package:pandive/features/dives/logic/export/profile_table.dart';
import 'package:pandive/features/dives/logic/export/sample_period.dart';
import 'package:pandive/features/dives/widgets/list/choice_sheet.dart';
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
  if (format == _Format.pdf) return exportDivePdf(context, db, dive);
  final step = await _pickStep(context, profile);
  if (step == null || !context.mounted) return;
  if (format == _Format.pdfData) {
    return exportDivePdf(context, db, dive, withData: true, sampleStep: step);
  }
  final messenger = ScaffoldMessenger.of(context);
  final File file;
  try {
    file = await withProgress(context, t.exporting, () async {
      final csv = ProfileTable.of(profile, db.gasPerSample(dive.id),
              db.diveTanks(dive.id), t)
          .every(step)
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

/// Asks how often to take a sample: the original interval or a longer one,
/// with how many rows each gives. 1 = every sample; null if dismissed.
Future<int?> _pickStep(BuildContext context, DiveProfile profile) {
  final t = AppLocalizations.of(context);
  final interval = profile.intervalSeconds;
  final n = profile.depths.length;
  final steps = [
    for (final s in samplePeriodSteps(interval))
      if (thinnedCount(n, s) < n) s,
  ];
  if (steps.isEmpty) return Future.value(1);
  return showChoiceSheet(context, t.samplePeriod, [
    Choice(Icons.timeline, t.samplePeriodOriginal(interval), 1,
        subtitle: t.samplesCount(n)),
    for (final s in steps)
      Choice(Icons.more_time, samplePeriodLabel(s * interval, t), s,
          subtitle: t.samplesCount(thinnedCount(n, s))),
  ]);
}
