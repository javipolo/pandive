/// Exports a dive to PDF: draws the profile chart, downloads the map of the
/// site, builds the document and shares it (or saves it, on Linux).
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/map_snapshot.dart';
import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/theme/app_theme.dart';
import 'package:pandive/core/widgets/profile_chart.dart';
import 'package:pandive/core/widgets/progress_dialog.dart';
import 'package:pandive/core/widgets/render_png.dart';
import 'package:pandive/features/dives/logic/dive_pdf.dart';
import 'package:pandive/features/dives/widgets/gas_segments.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Whether the export is offered (web: not yet, no files).
bool get canExportDivePdf => !isWeb;

Future<void> exportDivePdf(
    BuildContext context, DivemateDb db, Dive dive) async {
  final t = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final site = dive.placeId == null ? null : db.getSite(dive.placeId!);
  final hasCoords = site != null && site.hasCoords;
  Uint8List? map;
  final File file;
  try {
    file = await withProgress(context, t.exporting, () async {
      final mapJob = hasCoords
          ? siteMapPng(site.lat!, site.lon!)
          : Future<Uint8List?>.value();
      final chart = await _chartPng(context, db, dive, t);
      map = await mapJob;
      final bytes = await buildDivePdf(
          db: db, dive: dive, t: t, chartPng: chart, mapPng: map);
      final dir = await getTemporaryDirectory();
      return File('${dir.path}/${divePdfName(dive)}')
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

/// "pandive_2026-04-15_El_Fitó.pdf".
String divePdfName(Dive dive) {
  final place = (dive.place ?? '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}-]+', unicode: true), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return '${[
    'pandive',
    if (dive.date != null) DateFormat('yyyy-MM-dd', 'en').format(dive.date!),
    if (place.isNotEmpty) place else '${dive.number ?? dive.id}',
  ].join('_')}.pdf';
}

// The chart on white paper: always light theme and unscaled text, whatever
// the app's settings.
Future<Uint8List?> _chartPng(BuildContext context, DivemateDb db, Dive dive,
    AppLocalizations t) async {
  final profile = db.diveProfile(dive.id);
  if (profile == null || profile.isEmpty || !context.mounted) return null;
  final gasChanges = buildGasChanges(db.gasPerSample(dive.id),
      profile.timesMinutes, db.cylinders(dive.id), t.gasAir);
  return renderWidgetPng(
    context,
    MediaQuery.withNoTextScaling(
      child: Container(
        width: 760,
        height: 285,
        color: Colors.white,
        padding: const EdgeInsets.only(top: 8),
        child: ProfileChart(profile: profile, gasChanges: gasChanges),
      ),
    ),
    theme: appTheme(Brightness.light),
    pixelRatio: 2.5,
  );
}
