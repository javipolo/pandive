// Tools that change or hand out the whole logbook.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/tools/logic/export_logbook.dart';
import 'package:pandive/features/tools/logic/link_buddies_tool.dart';
import 'package:pandive/features/tools/screens/debug_downloads_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';
import '../support/wait_for.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  setUp(() => db = tempLogbook());

  testWidgets('links the buddies written only as text', (tester) async {
    final id = newDive(db, DateTime(2024, 5, 1, 10), buddy: 'Ana');
    await pumpAndGo(tester, (c) => runLinkBuddies(c, db));
    expect(db.listBuddies(), isEmpty); // not before confirming
    await tapText(tester, t.linkBuddies);
    expect(find.text(t.linkBuddiesResult(1)), findsOne);
    expect(db.diveBuddies(id).single.name, 'Ana');
  });

  testWidgets('a tool that fails says so', (tester) async {
    await pumpAndGo(tester, (c) => runLinkBuddies(c, db));
    db.close();
    await tapText(tester, t.linkBuddies);
    expect(find.textContaining(t.errorSave('')), findsOne);
  });

  testWidgets('going back to a dive deletes the later ones', (tester) async {
    db.addComputer('AA', 'Perdix');
    db.setFingerprintFor('AA', 'last');
    newDive(db, DateTime(2024, 5, 1, 10), number: 1, place: 'Medes');
    newDive(db, DateTime(2024, 5, 2, 10), number: 2, place: 'Tossa');
    await pumpScreen(tester, DebugDownloadsScreen(db: db));
    await tapText(tester, 'Medes');
    expect(find.text(t.debugSyncConfirmNoFingerprint('1')), findsOne);
    await tapText(tester, t.confirm);
    expect([for (final d in db.listDives()) d.place], ['Medes']);
    expect(db.fingerprintFor('AA'), '');
  });

  for (final (name, export, content) in [
    ('pandive.ddb', exportDdb, 'SQLite format 3'),
    ('pandive.ssrf', exportSubsurface, '<divelog'),
    (null, exportAllSites, 'Medes'),
  ]) {
    testWidgets('exports the logbook as ${name ?? 'sites'}', (tester) async {
      final dir = Directory.systemTemp.createTempSync('pandive_export');
      addTearDown(() => dir.deleteSync(recursive: true));
      useAppDir(dir);
      String? shared;
      const share = MethodChannel('dev.fluttercommunity.plus/share');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(share, (c) async {
        shared = ((c.arguments as Map)['paths'] as List).single as String;
        return 'ok';
      });
      newDive(db, DateTime(2024, 5, 1, 10), place: 'Medes');
      db.createSite(const SiteDraft(name: 'Medes'));
      // Twice: the file of the first time doesn't get in the way.
      for (var i = 0; i < 2; i++) {
        shared = null;
        await pumpAndGo(tester, (c) => export(c, db), settle: false);
        await waitUntil(tester, () => shared != null);
      }
      if (name != null) expect(shared, endsWith(name));
      final bytes = File(shared!).readAsBytesSync();
      expect(String.fromCharCodes(bytes), contains(content));
    });
  }

  testWidgets('without computers there is nothing to go back to',
      (tester) async {
    await pumpScreen(tester, DebugDownloadsScreen(db: db));
    expect(find.text(t.noComputers), findsOne);
  });
}
