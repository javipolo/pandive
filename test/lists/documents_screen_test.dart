// Diver's documents: the list, one document and its expiry.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/widgets/save_action.dart';
import 'package:pandive/features/documents/screens/document_edit_screen.dart';
import 'package:pandive/features/documents/screens/documents_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';
import '../support/wait_for.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  late Directory dir;

  setUp(() {
    db = tempLogbook();
    dir = Directory.systemTemp.createTempSync('pandive_docs');
    addTearDown(() => dir.deleteSync(recursive: true));
    useAppDir(dir);
  });

  int add(String title, {DateTime? expires}) {
    File('${dir.path}/documents/$title.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync(const [0]);
    return db.createDocument(
        title: title,
        expiryDate: expires,
        fileName: '$title.jpg');
  }

  bool stored(String title) =>
      File('${dir.path}/documents/$title.jpg').existsSync();

  Future<void> open(WidgetTester tester) async {
    // Not settled yet: a spinner turns until the images' folder is known.
    await pumpScreen(tester, DocumentsScreen(db: db), settle: false);
    await waitUntil(tester,
        () => find.byType(CircularProgressIndicator).evaluate().isEmpty);
  }

  testWidgets('says which ones have expired, or are about to', (tester) async {
    final now = DateTime.now();
    add('Insurance', expires: DateTime(now.year - 1));
    add('Medical', expires: now.add(const Duration(days: 10)));
    add('Licence', expires: DateTime(now.year + 2));
    add('Nitrox');
    await open(tester);
    expect(find.text('Insurance'), findsOneWidget);
    expect(find.text('Nitrox'), findsOneWidget);
    for (final label in [t.docExpired, t.docExpiresSoon, t.docValid]) {
      expect(find.textContaining(label), findsOne, reason: label);
    }
  }, variant: onLinux);

  testWidgets('one that expires is not saved until it has its date',
      (tester) async {
    final id = add('Nitrox');
    await pumpScreen(
        tester, DocumentEditScreen.edit(db: db, doc: db.getDocument(id)!));
    await tapOn(tester, find.byType(Switch));
    await tapOn(tester, find.byType(SaveAction));
    expect(find.byType(SnackBar), findsOne);
    await tapOn(tester, find.byIcon(Icons.event_outlined));
    await tapText(tester, 'OK');
    await tapOn(tester, find.byType(SaveAction));
    expect(db.getDocument(id)!.expiryDate, isNotNull);
  }, variant: onLinux);

  testWidgets('a document can be edited, but not left without a title',
      (tester) async {
    final id = add('Nitrox');
    await open(tester);
    await tapText(tester, 'Nitrox');
    await tapOn(tester, find.byTooltip(t.edit));
    final title = find.widgetWithText(TextField, t.docTitle);
    await tester.enterText(title, ' ');
    await tapText(tester, t.save);
    expect(find.text(t.docTitleRequired), findsOneWidget);
    await tester.enterText(title, 'Trimix');
    await tapText(tester, t.save);
    expect(db.getDocument(id)!.title, 'Trimix');
    expect(find.text('Trimix'), findsWidgets);
  }, variant: onLinux);

  testWidgets('deleting some deletes their images too', (tester) async {
    add('Insurance');
    add('Nitrox');
    await open(tester);
    await tester.longPress(find.text('Nitrox'));
    await tester.pumpAndSettle();
    await tapOn(tester, find.byTooltip(t.delete));
    await tester.tap(find.widgetWithText(FilledButton, t.delete));
    await waitUntil(tester, () => !stored('Nitrox'));
    expect([for (final d in db.listDocuments()) d.title], ['Insurance']);
    expect(stored('Insurance'), isTrue);
  }, variant: onLinux);
}
