// Tools that change or hand out the whole logbook.

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/tools/logic/link_buddies_tool.dart';
import 'package:pandive/features/tools/screens/debug_downloads_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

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

  testWidgets('without computers there is nothing to go back to',
      (tester) async {
    await pumpScreen(tester, DebugDownloadsScreen(db: db));
    expect(find.text(t.noComputers), findsOne);
  });
}
