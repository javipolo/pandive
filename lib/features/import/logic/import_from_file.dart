/// Imports from a file already on disk: the SSI CSV, the sites JSON and the
/// Subsurface/UDDF XML. Used by the Tools pickers and by files shared or opened
/// with PanDive (e.g. a document received on WhatsApp), whose kind is guessed
/// from the content because the name/MIME type may not say.
library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/ssi_csv_import.dart';
import 'package:pandive/core/import/subsurface_import.dart';
import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/core/widgets/dialogs/import_progress.dart';
import 'package:pandive/core/widgets/dialogs/progress_dialog.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/features/import/screens/import_dives_screen.dart';
import 'package:pandive/features/import/screens/import_ssi_screen.dart';
import 'package:pandive/features/sites/logic/site_import.dart';
import 'package:pandive/features/sites/screens/import_sites_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

enum IncomingKind { ddb, subsurface, sitesJson, ssiCsv }

/// Kind of file from its first bytes: SQLite header = .ddb, XML = Subsurface,
/// JSON array/object = sites, anything else = CSV (SSI).
IncomingKind detectIncomingKind(List<int> head) {
  const sqlite = 'SQLite format 3';
  if (head.length >= sqlite.length &&
      String.fromCharCodes(head.take(sqlite.length)) == sqlite) {
    return IncomingKind.ddb;
  }
  var text = utf8.decode(head, allowMalformed: true);
  if (text.startsWith('﻿')) text = text.substring(1); // BOM
  text = text.trimLeft();
  if (text.startsWith('<')) return IncomingKind.subsurface;
  if (text.startsWith('[') || text.startsWith('{')) {
    return IncomingKind.sitesJson;
  }
  return IncomingKind.ssiCsv;
}

Future<IncomingKind> detectFileKind(String path) async {
  final f = await File(path).open();
  try {
    return detectIncomingKind(await f.read(512));
  } finally {
    await f.close();
  }
}

/// Opens the import of the file at [path]. Whatever goes wrong with the file is
/// told to the user.
typedef FileImport = Future<void> Function(
    BuildContext context, DivemateDb db, String path);

/// Lets the user pick a file and imports it with [import].
Future<void> pickAndImport(
    BuildContext context, DivemateDb db, FileImport import) async {
  final path = (await FilePicker.pickFile())?.path;
  if (path != null && context.mounted) await import(context, db, path);
}

String _unreadable(AppLocalizations t, Object e) => t.unreadableFile('$e');

/// Parses the SSI CSV (with a "reading" notice) and opens the review list.
Future<void> importSsiFile(BuildContext context, DivemateDb db, String path) =>
    reportErrors(context, _unreadable, () async {
      final plan = await withProgress(
          context,
          AppLocalizations.of(context).readingFile,
          () async => planSsiImport(db, await File(path).readAsString()));
      if (!context.mounted) return;
      if (plan.entries.isEmpty) {
        return _nothingToImport(context, unreadable: plan.skipped);
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ImportSsiScreen(
              db: db, entries: plan.entries, unreadable: plan.skipped)));
    });

/// Plans the sites JSON import and opens its preview.
Future<void> importSitesFile(
        BuildContext context, DivemateDb db, String path) =>
    reportErrors(context, _unreadable, () async {
      final t = AppLocalizations.of(context);
      final messenger = ScaffoldMessenger.of(context);
      final plan = await withProgress(context, t.readingFile,
          () async => planSiteImport(db, await File(path).readAsString()));
      if (!context.mounted) return;
      if (plan.sites.isEmpty) {
        return _nothingToImport(context, unreadable: plan.unreadable);
      }
      final n = await Navigator.of(context).push<int>(MaterialPageRoute(
          builder: (_) => ImportSitesScreen(
              db: db, entries: plan.sites, unreadable: plan.unreadable)));
      if (n != null && n > 0) {
        messenger.showSnackBar(SnackBar(content: Text(t.importResult(n))));
      }
    });

/// Reads the dives of a Subsurface or UDDF XML and opens the review list.
Future<void> importSubsurfaceFile(
        BuildContext context, DivemateDb db, String path) =>
    reportErrors(context, _unreadable, () async {
      final t = AppLocalizations.of(context);
      final messenger = ScaffoldMessenger.of(context);
      final nav = Navigator.of(context);
      final (file, (:rows, :unreadable)) =
          await withProgressBar(context, t.readingFile, (p) async {
        final file = openDiveXml(await File(path).readAsString());
        return (file, await file.review(db, onProgress: p));
      });
      if (!context.mounted) return;
      if (rows.isEmpty) {
        return _nothingToImport(context, unreadable: unreadable);
      }
      await nav.push(MaterialPageRoute<void>(
          builder: (_) => ImportDivesScreen(
              rows: rows,
              unreadable: unreadable,
              onImport: (context, keys) async {
                final n = await withProgressBar(context,
                    AppLocalizations.of(context).importing,
                    (p) => file.importInto(db, only: keys, onProgress: p));
                showImportedDives(nav);
                messenger.showSnackBar(SnackBar(
                    content: Text(t.importSubsurfaceResult(n))));
              })));
    });

void _nothingToImport(BuildContext context, {int unreadable = 0}) {
  final t = AppLocalizations.of(context);
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(unreadable > 0
          ? t.importUnreadable(unreadable)
          : t.nothingToImport)));
}

/// A file shared/opened with PanDive: routes it by content. A .ddb goes to
/// [onDdb] (the preview with its import options).
Future<void> openIncomingFile(BuildContext context, DivemateDb db, String path,
        void Function(String path) onDdb) =>
    reportErrors(context, _unreadable, () async {
      final kind = await detectFileKind(path);
      if (!context.mounted) return;
      switch (kind) {
        case IncomingKind.ddb:
          onDdb(path);
        case IncomingKind.ssiCsv:
          await importSsiFile(context, db, path);
        case IncomingKind.sitesJson:
          await importSitesFile(context, db, path);
        case IncomingKind.subsurface:
          await importSubsurfaceFile(context, db, path);
      }
    });
