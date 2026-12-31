// SSI CSV review screen: untick, import only the ticked ones and
// go back to the root asking for the dives list.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/ssi_csv_import.dart';
import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/features/import/screens/import_ssi_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

import '../support/new_dive.dart';
import '../support/wait_for.dart';

void main() {
  late Directory tmp;
  late DivemateDb db;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pandive_ssi_ui');
    DivemateDb.createEmpty('${tmp.path}/a.ddb').close();
    db = DivemateDb.open('${tmp.path}/a.ddb');
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  testWidgets('unticking one and importing the rest', (tester) async {
    final entries = [
      for (final (i, site) in ['Uno', 'Dos', 'Tres'].indexed)
        SsiPlanEntry(
            SsiDive(date: DateTime(2026, 4, 10 + i, 10), site: site,
                hasTime: true, minutes: 40, depth: 12)),
    ];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ImportSsiScreen(db: db, entries: entries))),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('(3)'), findsOneWidget);

    await tester.tap(find.text('Dos'));
    await tester.pump();
    expect(find.textContaining('(2)'), findsOneWidget);

    await tester.tap(find.textContaining('(2)'));
    await waitUntil(
        tester, () => find.text('open').evaluate().isNotEmpty);
    expect(find.text('open'), findsOneWidget); // back at the root
    expect(homeSectionRequest.value, HomeSection.dives);
    expect(db.listDives().map((d) => d.place).toSet(), {'Uno', 'Tres'});
  });

  testWidgets('completing existing dives: the amber one is filled in, not duplicated',
      (tester) async {
    final id = newDive(db, DateTime(2026, 4, 10, 10));
    final entries = [
      SsiPlanEntry(
          SsiDive(date: DateTime(2026, 4, 10, 10), site: 'Medas',
              hasTime: true, minutes: 40, depth: 12),
          matchId: id),
      SsiPlanEntry(SsiDive(date: DateTime(2026, 4, 11, 10), site: 'Nueva',
          hasTime: true, minutes: 40, depth: 12)),
    ];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ImportSsiScreen(db: db, entries: entries),
    ));
    expect(find.textContaining('(1)'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.textContaining('(2)'), findsOneWidget);

    await tester.tap(find.textContaining('(2)'));
    await waitUntil(tester, () => db.listDives().length == 2);
    expect(db.listDives(), hasLength(2));
    expect(db.listDives().map((d) => d.place).toSet(), {'Medas', 'Nueva'});
  });
}
