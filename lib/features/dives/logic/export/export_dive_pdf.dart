/// Exports a dive to PDF: downloads the map of the site, builds the document and shares it (or saves it, on Linux).
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/services/map_snapshot.dart';
import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/features/dives/logic/export/dive_file_name.dart';
import 'package:pandive/features/dives/logic/export/dive_pdf.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// [withData] adds the table with the samples of the profile, one of every
/// [sampleStep].
Future<void> exportDivePdf(BuildContext context, DivemateDb db, Dive dive,
    {bool withData = false, int sampleStep = 1}) async {
  final t = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final site = dive.placeId == null ? null : db.getSite(dive.placeId!);
  final hasCoords = site != null && site.hasCoords;
  Uint8List? map;
  final File file;
  try {
    file = await withProgress(context, t.exporting, () async {
      if (hasCoords) map = await siteMapPng(site.lat!, site.lon!);
      final bytes = await buildDivePdf(
          db: db, dive: dive, t: t, mapPng: map, withData: withData,
          sampleStep: sampleStep);
      final dir = await getTemporaryDirectory();
      return File('${dir.path}/${diveFileName(dive, 'pdf')}')
          .writeAsBytes(bytes, flush: true);
    });
  } catch (e) {
    debugPrint('dive pdf: $e');
    messenger.showSnackBar(SnackBar(content: Text(t.exportPdfFailed)));
    return;
  }
  if (hasCoords && map == null) {
    messenger.showSnackBar(SnackBar(content: Text(t.pdfWithoutMap)));
  }
  await shareOrSaveFile(file);
}
