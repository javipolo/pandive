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
import 'package:pandive/features/documents/screens/crop_screen.dart';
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
      db.insertDocument(title: 'Nitrox — Łódź €', expires: false, fileName: 'a.jpg');
      db.insertDocument(title: 'Lost', expires: false, fileName: 'no.jpg');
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

      db.insertDocument(title: 'Nitrox', expires: false, fileName: 'a.jpg');
      await syncDocNotifications(db, t);
      expect(calls.where((c) => c.method.contains('ermission')), isEmpty);

      final now = DateTime.now();
      final id = db.insertDocument(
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
