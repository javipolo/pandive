// Importing a Subsurface/UDDF file: what the review list says and importing only
// what was ticked.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/import/dive_import_row.dart';
import 'package:pandive/core/import/subsurface_import.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/import/screens/import_dives_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

import '../support/temp_logbook.dart';

const _ssrf = """
<divelog><divesites><site uuid='aa' name='Medes' gps='42.05 3.22'/></divesites>
<dives>
<dive date='2024-05-01' time='10:00:00' divesiteid='aa' duration='40:00 min'>
  <divecomputer model='X'><depth max='18.5 m' mean='9 m'/>
  <sample time='1:00 min' depth='10 m'/>
  <sample time='2:00 min' depth='18.5 m'/></divecomputer></dive>
<dive time='10:00:00' duration='1:00 min'/>
<dive date='2024-05-02' time='10:00:00' duration='50:00 min'/>
<dive date='2024-05-03' time='10:00:00' duration='60:00 min'/>
</dives></divelog>""";

const _uddf = """
<uddf version="3.2.1"><divesite><site id="s"><name>Medes</name></site></divesite>
<profiledata><repetitiongroup>
<dive id="d1"><informationbeforedive><link ref="s"/>
<datetime>2024-05-01T10:00:00</datetime></informationbeforedive>
<informationafterdive><greatestdepth>18.5</greatestdepth>
<diveduration>2400</diveduration></informationafterdive></dive>
</repetitiongroup></profiledata></uddf>""";

void main() {
  test('the review lists the dated dives, marking those already there',
      () async {
    final db = tempLogbook();
    db.importExternalDive(ExternalDive(when: DateTime(2024, 5, 2, 10)));
    final steps = <(int, int)>[];
    final (:rows, :unreadable) = await openDiveXml(_ssrf)
        .review(db, onProgress: (d, t) => steps.add((d, t)));
    expect([for (final r in rows) r.when.day], [3, 2, 1]); // most recent first
    expect([for (final r in rows) r.duplicate], [false, true, false]);
    expect(rows.last.place, 'Medes');
    expect(rows.last.minutes, 40);
    expect(rows.last.maxDepth, 18.5);
    expect(unreadable, 1); // no date
    expect(steps, [(4, 4)]);
    expect(db.listDives(), hasLength(1)); // nothing written
  });

  test('only the ticked dives are imported, whole', () async {
    final db = tempLogbook();
    final file = openDiveXml(_ssrf);
    final rows = (await file.review(db)).rows;
    final first = rows.singleWhere((r) => r.when.day == 1);
    expect(await file.importInto(db, only: {first.key}), 1);
    final d = db.listDives().single;
    expect(d.place, 'Medes');
    expect(db.getSite(d.placeId!)!.lat, closeTo(42.05, 1e-6));
    expect(db.diveProfile(d.id)!.depths, contains(10));
  });

  test('UDDF goes through the same review', () async {
    final row = (await openDiveXml(_uddf).review(tempLogbook())).rows.single;
    expect((row.place, row.minutes, row.maxDepth), ('Medes', 40, 18.5));
  });

  test('a file without dives is told apart before touching a logbook', () {
    expect(openDiveXml('not a dive log').isEmpty, isTrue);
    expect(openDiveXml(_uddf).isEmpty, isFalse);
  });

  testWidgets('a dive already in the logbook cannot be ticked', (tester) async {
    Set<int>? imported;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ImportDivesScreen(
        rows: [
          DiveImportRow(key: 7, when: DateTime(2024, 5, 3), place: 'New'),
          DiveImportRow(
              key: 8,
              when: DateTime(2024, 5, 2),
              place: 'Old',
              duplicate: true),
          DiveImportRow(key: 9, when: DateTime(2024, 5, 1), place: 'Other'),
        ],
        onImport: (_, keys) async => imported = {...keys},
      ),
    ));
    await tester.tap(find.text('Old'));
    await tester.tap(find.text('Other'));
    await tester.pump();
    await tester.tap(find.byType(FilledButton)); // "… (1)"
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).last); // confirm
    await tester.pumpAndSettle();
    expect(imported, {7});
  });

  testWidgets('says so if the import fails', (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ImportDivesScreen(
        rows: [DiveImportRow(key: 1, when: DateTime(2024, 5, 3))],
        onImport: (_, _) async => throw StateError('disk full'),
      ),
    ));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('disk full'), findsOneWidget);
  });
}
