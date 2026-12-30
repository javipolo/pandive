// Looking for dive computers nearby, with a simulated Bluetooth.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/dive_computer/screens/computer_pick_screen.dart';
import 'package:pandive/features/dive_computer/screens/scan_screen.dart';
import 'package:pandive/features/dive_computer/widgets/scan_widgets.dart';
import 'package:pandive/l10n/app_localizations_en.dart';
import 'package:material_ui/material_ui.dart';

import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  final t = AppLocalizationsEn();
  late DivemateDb db;
  late FutureOr<bool> bluetooth;
  MockStreamHandlerEventSink? found;
  var listening = 0;

  setUp(() {
    db = tempLogbook();
    bluetooth = true;
    listening = 0;
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('pandive/dc'), (c) async {
      switch (c.method) {
        case 'btEnabled':
          return await bluetooth;
        case 'enableBt':
          bluetooth = true;
        case 'matchName':
          final name = (c.arguments as Map)['name'] as String;
          return name.startsWith('Perdix') ? 'Shearwater\tPerdix' : null;
      }
      return null;
    });
  });

  // The scan's spinner never settles: just enough turns for the channels.
  Future<void> turns(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> open(WidgetTester tester, {bool settle = false}) async {
    // Here and not in setUp, to deliver with the test's clock.
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('pandive/dc/scan'),
        MockStreamHandler.inline(onListen: (_, sink) {
          listening++;
          found = sink;
        }, onCancel: (_) => listening--));
    await pumpScreen(tester, ScanScreen(db: db),
        settle: settle);
    await turns(tester);
  }

  Future<void> see(WidgetTester tester, String name, bool likely) async {
    found!.success({'name': name, 'id': 'id-$name', 'rssi': -50, 'likely': likely});
    await turns(tester);
  }

  testWidgets('lists the dive computers, and the rest if asked',
      (tester) async {
    await open(tester);
    await see(tester, 'Perdix 1', true);
    await see(tester, 'Headphones', false);
    expect(find.text('Perdix 1'), findsOne);
    expect(find.text('Headphones'), findsNothing);
    await tester.tap(find.text(t.showAllDevices));
    await tester.pump();
    expect(find.text('Headphones'), findsOne);
  }, variant: onLinux);

  testWidgets('a computer it does not know is not saved', (tester) async {
    await open(tester);
    await see(tester, 'Toaster', true);
    await tester.tap(find.text('Toaster'));
    await turns(tester);
    expect(find.byType(AlertDialog), findsOne);
    expect(db.listComputers(), isEmpty);
    expect(listening, 0);
  }, variant: onLinux);

  testWidgets('with Bluetooth off it offers to turn it on', (tester) async {
    bluetooth = false;
    await open(tester, settle: true);
    expect(find.text(t.btDisabled), findsOne);
    await tester.tap(find.text(t.enableBluetooth));
    await tester.pump();
    await tester.pump();
    expect(find.text(t.scanningHint), findsOne);
  }, variant: onLinux);

  testWidgets('leaving before it starts does not start the scan',
      (tester) async {
    final answer = Completer<bool>();
    bluetooth = answer.future;
    await open(tester);
    await tester.pumpWidget(const SizedBox());
    answer.complete(true);
    await tester.pumpAndSettle();
    expect(listening, 0);
  }, variant: onLinux);

  testWidgets('trying again after an error leaves one scan running',
      (tester) async {
    await open(tester);
    found!.error(code: 'scan', message: 'busy');
    await turns(tester);
    expect(find.textContaining('busy'), findsOne);
    await tester.tap(find.text(t.retry));
    await turns(tester);
    expect(listening, 1);
  }, variant: onLinux);

  testWidgets('rechecking asks how many dives, from 1 up', (tester) async {
    int? count;
    await pumpAndGo(tester, (c) async => count = await askRecentDiveCount(c));
    await tapOn(tester, find.byIcon(Icons.add));
    await tapOn(tester, find.widgetWithText(FilledButton, t.sync));
    expect(count, 6);
    await tapText(tester, 'go');
    for (var i = 0; i < 6; i++) {
      await tapOn(tester, find.byIcon(Icons.remove));
    }
    await tapOn(tester, find.widgetWithText(FilledButton, t.sync));
    expect(count, 1);
    await tapText(tester, 'go');
    await tapText(tester, t.cancel);
    expect(count, isNull);
  }, variant: onLinux);

  testWidgets('a saved computer can be deleted', (tester) async {
    db.addComputer('AA', 'Perdix 1', vendor: 'Shearwater', product: 'Perdix');
    await pumpScreen(tester, ComputerPickScreen(db: db));
    await tapOn(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, t.delete);
    expect(db.listComputers(), hasLength(1)); // it asks first
    await tapOn(tester, find.widgetWithText(FilledButton, t.delete));
    expect(find.text(t.noComputers), findsOne);
    expect(db.listComputers(), isEmpty);
  }, variant: onLinux);
}
