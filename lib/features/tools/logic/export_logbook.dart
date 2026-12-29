/// Export the whole logbook: DiveMate (native .ddb), Subsurface (.ssrf XML) and
/// its sites (JSON).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/export/subsurface_export.dart';
import 'package:pandive/core/services/share_file.dart';
import 'package:pandive/core/widgets/dialogs/import_progress.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/features/sites/logic/export_sites.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Shares what [build] writes; says so if it can't be written.
Future<void> _export(
        BuildContext context, Future<File> Function() build) =>
    reportErrors(context, (t, e) => t.exportFailed('$e'),
        () async => shareOrSaveFile(await build()));

/// Shares a consistent copy of the logbook (not the file in use), with a clean
/// name.
Future<void> exportDdb(BuildContext context, DivemateDb db) => _export(
    context,
    () => withProgress(context, AppLocalizations.of(context).exporting,
            () async {
          final dir = await getTemporaryDirectory();
          final file = File('${dir.path}/pandive.ddb');
          // snapshotTo doesn't overwrite.
          if (file.existsSync()) file.deleteSync();
          db.snapshotTo(file.path);
          return file;
        }));

/// Exports all sites to JSON (the "Import sites" format).
Future<void> exportAllSites(BuildContext context, DivemateDb db) => _export(
    context,
    () => withProgress(context, AppLocalizations.of(context).exporting,
        () => writeSitesJson(db.listSites())));

/// Generates the Subsurface XML (with a progress bar) and shares it.
Future<void> exportSubsurface(BuildContext context, DivemateDb db) => _export(
    context,
    () => withProgressBar(context,
            title: AppLocalizations.of(context).exporting, (p) async {
          final xml = await buildSubsurfaceXml(db, onProgress: p);
          final dir = await getTemporaryDirectory();
          return File('${dir.path}/pandive.ssrf').writeAsString(xml);
        }));
