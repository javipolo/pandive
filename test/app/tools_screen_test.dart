// Tools that change the logbook in bulk: what they do and what they say.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/features/tools/screens/tools_screen.dart';
import 'package:pandive/features/tools/screens/trash_screen.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  late DivemateDb db;

  setUp(() => db = tempLogbook());

  Future<void> open(WidgetTester tester) async => pumpScreen(
      tester, ToolsScreen(settings: await testSettings(), db: db));

  List<String> tags(int id) => [for (final t in db.diveTags(id)) t.name];

  testWidgets('hashtags in the comments become tags', (tester) async {
    final id = newDive(db, DateTime(2024), comments: 'Great #wreck dive');
    await open(tester);
    final before = dataRevision.value;
    await tapText(tester, 'Import #hashtags from comments as tags');
    await tapText(tester, 'Cancel');
    expect(tags(id), isEmpty);
    expect(dataRevision.value, before);
    await tapText(tester, 'Import #hashtags from comments as tags');
    await tapText(tester, 'Remove hashtags from comments');
    await tapText(tester, 'Confirm');
    expect(tags(id), ['wreck']);
    expect(db.getDive(id)!.comments, isNot(contains('#')));
    expect(find.text('1 tags assigned.'), findsOneWidget);
    expect(dataRevision.value, greaterThan(before));
  });

  testWidgets('tags are written as hashtags, and kept unless asked',
      (tester) async {
    final id = newDive(db, DateTime(2024), comments: 'Great dive');
    db.addTagToDives(db.findOrCreateTag('wreck'), [id]);
    await open(tester);
    await tapText(tester, 'Tags to #hashtags in comments');
    await tapText(tester, 'Confirm');
    expect(db.getDive(id)!.comments, allOf(contains('Great dive'), contains('#wreck')));
    expect(tags(id), ['wreck']);
  });

  testWidgets('clean-up deletes only what no dive uses, once confirmed',
      (tester) async {
    newDive(db, DateTime(2024), buddy: 'Ana');
    db.backfillBuddyIds();
    db.findOrCreateBuddy('Nobody');
    await open(tester);
    await tapText(tester, 'Delete buddies with no dives');
    await tapText(tester, 'Cancel');
    expect(db.listBuddies(), hasLength(2));
    await tapText(tester, 'Delete buddies with no dives');
    await tapText(tester, 'Delete');
    expect([for (final b in db.listBuddies()) b.name], ['Ana']);
    expect(find.text('1 buddies deleted'), findsOneWidget);
  });

  testWidgets('renumbering shows the changes first', (tester) async {
    newDive(db, DateTime(2024, 1, 1), number: 1);
    newDive(db, DateTime(2024, 1, 2), number: 7);
    await open(tester);
    await tapText(tester, 'Renumber dives');
    expect(find.text('#7  →  #2'), findsOneWidget);
    await tapOn(tester, find.widgetWithText(FilledButton, 'Renumber dives'));
    expect([for (final d in db.listDives()) d.number], [2, 1]);
    await tapText(tester, 'Renumber dives');
    expect(find.byType(AlertDialog), findsNothing); // nothing left to do
  });

  testWidgets('the trash gives dives back or deletes them for good',
      (tester) async {
    final a = newDive(db, DateTime(2024, 1, 1), number: 1, place: 'Medes');
    final b = newDive(db, DateTime(2024, 1, 2), number: 2, place: 'Tossa');
    db.deleteDives([a, b]);
    await pumpScreen(tester, TrashScreen(db: db));
    await tapText(tester, 'Restore'); // nothing ticked
    expect(db.listDives(), isEmpty);
    await tapOn(tester, find.textContaining('Medes'));
    await tapText(tester, 'Restore');
    expect(db.listDives().single.id, a);
    await tapOn(tester, find.byTooltip('Select all'));
    await tapText(tester, 'Delete permanently');
    await tapText(tester, 'Cancel');
    expect(db.listDeletedDives(), hasLength(1));
    await tapText(tester, 'Delete permanently');
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete permanently'));
    expect(db.listDeletedDives(), isEmpty);
    expect(find.text('No deleted dives'), findsOneWidget);
  });
}
