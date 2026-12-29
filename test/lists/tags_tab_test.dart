// List tabs: deleting one row asks first, and the selection mode ends when
// nothing is left ticked.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/selection_bar.dart';
import 'package:pandive/features/tags/screens/tags_tab.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/temp_logbook.dart';

void main() {
  late DivemateDb db;

  Future<void> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await Settings.load();
    db = tempLogbook();
    db.findOrCreateTag('deep');
    db.findOrCreateTag('night');
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: TagsTab(db: db, settings: settings),
    ));
  }

  testWidgets('deleting one tag asks first', (tester) async {
    await open(tester);
    Future<void> tapDelete() async {
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.textContaining('"deep"'), findsOneWidget);
    }

    await tapDelete();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(db.listTags(), hasLength(2));

    await tapDelete();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect([for (final t in db.listTags()) t.name], ['night']);
    expect(find.text('deep'), findsNothing);
  });

  testWidgets('selection mode starts on long press, ends when empty',
      (tester) async {
    await open(tester);
    await tester.longPress(find.text('deep'));
    await tester.pump();
    expect(find.byType(SelectionBar), findsOneWidget);
    await tester.tap(find.text('night'));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.text('night'));
    await tester.tap(find.text('deep'));
    await tester.pump();
    expect(find.byType(SelectionBar), findsNothing);
  });
}
