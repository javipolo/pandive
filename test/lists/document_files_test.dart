// A document's image: cropping it and the PDF with several; its reminders.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/doc_notifications.dart';
import 'package:pandive/features/documents/logic/document_export.dart';
import 'package:pandive/core/models/document.dart';
import 'package:pandive/features/documents/screens/crop_screen.dart';
import 'package:pandive/features/documents/screens/document_detail_screen.dart';
import 'package:pandive/features/documents/screens/document_edit_screen.dart';
import 'package:pandive/features/documents/screens/documents_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';
import '../support/wait_for.dart';

void main() {
  final t = AppLocalizationsEn();
  final wide = img.encodeJpg(img.Image(width: 60, height: 20));

  (int, int) size(Uint8List bytes) {
    final i = img.decodeImage(bytes)!;
    return (i.width, i.height);
  }

  /// Answers [channel] with [answer]; returns the calls it gets.
  List<MethodCall> listen(String channel, Object? Function(String) answer) {
    final calls = <MethodCall>[];
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(MethodChannel(channel), (c) async {
      calls.add(c);
      return answer(c.method);
    });
    return calls;
  }

  test('huge photos are reduced, the rest are left as they are', () {
    final huge = img.encodeJpg(img.Image(width: 4400, height: 1100));
    expect(size(downscaleForCrop(huge)), (2200, 550));
    expect(downscaleForCrop(wide), same(wide));
  });

  testWidgets('rotating turns the image, and reset undoes it', (tester) async {
    Uint8List? result;
    bool tall(Uint8List bytes) => size(bytes).$2 > size(bytes).$1;
    Future<void> crop({required bool reset}) async {
      result = null;
      await pumpAndGo(
          tester,
          (c) async => result = await Navigator.of(c).push<Uint8List>(
              MaterialPageRoute(builder: (_) => CropScreen(bytes: wide))),
          settle: false);
      bool ready() =>
          find.byType(CropScreen).evaluate().isNotEmpty &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty;
      await waitUntil(tester, ready, settle: false);
      await tester.tap(find.byTooltip(t.cropRotate));
      await tester.pump();
      await waitUntil(tester, ready);
      if (reset) await tapOn(tester, find.byTooltip(t.cropReset));
      // The image is read outside the test's clock.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(t.confirm));
      await waitUntil(tester, () => result != null);
    }

    await crop(reset: false);
    expect(tall(result!), true);
    await crop(reset: true);
    expect(tall(result!), false);
  });

  group('with documents', () {
    late DivemateDb db;
    late Directory dir;
    setUp(() {
      db = tempLogbook();
      dir = Directory.systemTemp.createTempSync('pandive_docfiles');
      addTearDown(() => dir.deleteSync(recursive: true));
    });

    testWidgets('the PDF skips a document whose image is missing',
        (tester) async {
      useAppDir(dir);
      final shared = listen('dev.fluttercommunity.plus/share', (_) => 'ok');
      File('${dir.path}/documents/a.jpg')
        ..createSync(recursive: true)
        ..writeAsBytesSync(wide);
      db.createDocument(title: 'Nitrox — Łódź €', expires: false, fileName: 'a.jpg');
      db.createDocument(title: 'Lost', expires: false, fileName: 'no.jpg');
      await pumpAndGo(tester, (c) => exportDocumentsPdf(c, db.listDocuments()),
          settle: false);
      await waitUntil(tester, () => shared.isNotEmpty);
      final path = ((shared.single.arguments as Map)['paths'] as List).single;
      final pdf = String.fromCharCodes(File(path as String).readAsBytesSync());
      expect(pdf, startsWith('%PDF'));
      expect('/Subtype/Image'.allMatches(pdf), hasLength(1));
      // The built-in fonts lack most of that title.
      expect(pdf, contains('Roboto'));
      expect(pdf, isNot(contains('Helvetica')));
    });

    testWidgets('an export that cannot be shared, or has nothing, says so',
        (tester) async {
      useAppDir(dir);
      listen('dev.fluttercommunity.plus/share',
          (_) => throw PlatformException(code: 'no', message: 'no app'));
      File('${dir.path}/documents/a.jpg')
        ..createSync(recursive: true)
        ..writeAsBytesSync(wide);
      db.createDocument(title: 'Nitrox', expires: false, fileName: 'a.jpg');
      Future<void> export(List<DiveDoc> docs, Finder said) async {
        await pumpAndGo(tester, (c) => exportDocumentsPdf(c, docs),
            settle: false);
        await waitUntil(tester, () => said.evaluate().isNotEmpty);
      }

      await export(db.listDocuments(), find.textContaining('no app'));
      await tester.pumpWidget(const SizedBox());
      await export(const [], find.text(t.nothingToExport));
    });

    testWidgets('a picked image becomes a document; a failure is told',
        (tester) async {
      useAppDir(dir);
      final picked = File('${dir.path}/photo.jpg')..writeAsBytesSync(wide);
      Object? answer = PlatformException(code: 'x', message: 'no camera');
      final asked = listen('plugins.flutter.io/image_picker', (_) {
        if (answer case final PlatformException e) throw e;
        return answer;
      });
      await pumpScreen(tester, DocumentsScreen(db: db), settle: false);
      await waitUntil(tester,
          () => find.byType(CircularProgressIndicator).evaluate().isEmpty);
      Future<void> pick(String source, bool Function() done) async {
        await tapOn(tester, find.byType(FloatingActionButton));
        await tester.tap(find.text(source));
        await waitUntil(tester, done, settle: false);
      }

      await pick(t.docSourceCamera,
          () => find.textContaining('no camera').evaluate().isNotEmpty);
      answer = null; // dismissed
      await pick(t.docSourceGallery, () => asked.length == 2);
      await tester.pumpAndSettle();
      expect(find.byType(CropScreen), findsNothing);
      answer = picked.path;
      await pick(
          t.docSourceGallery,
          () =>
              find.byType(CropScreen).evaluate().isNotEmpty &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty);
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle(); // the screen slides in
      await tester.tap(find.byTooltip(t.confirm));
      await waitUntil(
          tester, () => find.byType(DocumentEditScreen).evaluate().isNotEmpty);
      final kept = Directory('${dir.path}/documents').listSync();
      expect(kept, hasLength(1));
      // Leaving without saving leaves no image behind.
      Navigator.of(tester.element(find.byType(DocumentEditScreen))).pop();
      await waitUntil(tester,
          () => Directory('${dir.path}/documents').listSync().isEmpty);
      expect(db.listDocuments(), isEmpty);
    });

    testWidgets('its page shows it whole and deletes it with its image',
        (tester) async {
      useAppDir(dir);
      final image = File('${dir.path}/documents/a.jpg')
        ..createSync(recursive: true)
        ..writeAsBytesSync(wide);
      db.createDocument(
          title: 'Insurance',
          notes: 'Policy 7',
          expires: true,
          expiryDate: DateTime(2020),
          fileName: 'a.jpg');
      var deleted = false;
      await pumpAndGo(
          tester,
          (c) async => deleted = await Navigator.of(c).push<bool>(
                  MaterialPageRoute(
                      builder: (_) => DocumentDetailScreen(
                          db: db,
                          doc: db.listDocuments().single,
                          imagePath: image.path))) ??
              false);
      expect(find.text('Policy 7'), findsOne);
      expect(find.text(t.docExpired), findsOne);
      await waitUntil(tester,
          () => tester.getSize(find.byType(Image)).height > 0); // it loads
      await tapOn(tester, find.byType(Image));
      expect(find.byType(InteractiveViewer), findsOne);
      await tapOn(tester, find.byIcon(Icons.close));

      await tapOn(tester, find.byTooltip(t.delete));
      await tester.tap(find.widgetWithText(FilledButton, t.delete));
      await waitUntil(tester, () => deleted);
      expect(db.listDocuments(), isEmpty);
      expect(image.existsSync(), isFalse);
    }, variant: onLinux);

    test('reminds 30, 7 and 1 days before, and only if it is still ahead',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      listen('flutter_timezone', (_) => 'Europe/Madrid');
      final calls = listen(
          'dexterous.com/flutter/local_notifications', (_) => true);
      List<Map<Object?, Object?>> reminders() => [
            for (final c in calls)
              if (c.method == 'zonedSchedule') c.arguments as Map,
          ];

      db.createDocument(title: 'Nitrox', expires: false, fileName: 'a.jpg');
      await syncDocNotifications(db, t);
      expect(calls.where((c) => c.method.contains('ermission')), isEmpty);

      final now = DateTime.now();
      final id = db.createDocument(
          title: 'Insurance',
          expires: true,
          expiryDate: DateTime(now.year, now.month, now.day + 10),
          fileName: 'b.jpg');
      calls.clear();
      await syncDocNotifications(db, t);
      expect(calls.first.method, 'cancelAll');
      expect([for (final r in reminders()) r['body']], [
        for (final days in [7, 1, 0]) t.docNotifBody(days, 'Insurance'),
      ]);
      expect({for (final r in reminders()) r['payload']}, {'$id'});
    });
  });
}
