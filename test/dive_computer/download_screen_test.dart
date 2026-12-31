// The download screen against a simulated dive computer: what it asks for in
// each action and what it says when it can't download.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dive_computer/logic/computer_action.dart';
import 'package:pandive/features/dive_computer/screens/download_screen.dart';
import 'package:pandive/features/dive_computer/widgets/download_progress.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/new_dive.dart';
import '../support/temp_logbook.dart';
import '../support/wait_for.dart';

const _computer = DiveComputerRef(name: 'Perdix', address: 'AA:BB');

void main() {
  late DivemateDb db;
  late Map<Object?, Object?> asked;
  late bool allowed, btOn, oldAndroid;
  late List<Object?> requested;
  late Map<String, Object?> answer;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = tempLogbook()..setFingerprintFor('AA:BB', 'old');
    asked = {};
    allowed = btOn = true;
    oldAndroid = false;
    requested = [];
    answer = {
      'dives': [
        {'fingerprint': 'new', 'datetime': '2024-05-01T10:00:00'}
      ]
    };
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMessageHandler( // keeping the screen on
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (_) async => const StandardMessageCodec().encodeMessage([null]));
    m.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (c) async => {
              for (final p in requested = c.arguments as List<Object?>)
                p: (allowed ? PermissionStatus.granted : PermissionStatus.denied)
                    .index
            });
    m.setMockMethodCallHandler(const MethodChannel('pandive/dc'), (c) async {
      switch (c.method) {
        case 'scanNeedsLocation':
          return oldAndroid;
        case 'btEnabled':
          return btOn;
        case 'enableBt':
          btOn = true;
        case 'download':
          asked = c.arguments as Map<Object?, Object?>;
          return jsonEncode(answer);
      }
      return null;
    });
    m.setMockStreamHandler(const EventChannel('pandive/dc/progress'),
        MockStreamHandler.inline(onListen: (_, _) {}));
  });

  Future<AppLocalizations> open(WidgetTester tester, ComputerAction action,
      {int recentCount = 0, DiveComputerRef computer = _computer}) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DownloadScreen(
          computer: computer,
          db: db,
          action: action,
          recentCount: recentCount),
    ));
    await waitUntil(
        tester, () => find.byType(DownloadProgress).evaluate().isEmpty);
    return AppLocalizations.of(tester.element(find.byType(DownloadScreen)));
  }

  testWidgets('a name no longer recognised uses the model it was saved with',
      (tester) async {
    await open(tester, ComputerAction.downloadNew,
        computer: const DiveComputerRef(
            name: 'zzz', address: 'AA:BB', vendor: 'Heinrichs', product: 'X'));
    expect((asked['vendor'], asked['product']), ('Heinrichs', 'X'));
  });

  testWidgets('new dives stop at the last download', (tester) async {
    await open(tester, ComputerAction.downloadNew);
    expect((asked['fingerprint'], asked['maxDives']), ('old', 0));
  });

  testWidgets('rechecking reads the N most recent past it', (tester) async {
    await open(tester, ComputerAction.recheckRecent, recentCount: 7);
    expect((asked['fingerprint'], asked['maxDives']), ('', 7));
    expect(db.fingerprintFor('AA:BB'), 'old'); // nothing saved yet
  });

  testWidgets('marking as imported moves the starting point', (tester) async {
    final t = await open(tester, ComputerAction.markImported);
    expect((asked['fingerprint'], asked['maxDives']), ('', 1));
    expect(db.fingerprintFor('AA:BB'), 'new');
    expect(find.text(t.baselineDone), findsOneWidget);
  });

  testWidgets('saves only the dives left ticked', (tester) async {
    answer = {
      'dives': [
        for (final day in ['01', '02', '03'])
          {'fingerprint': day, 'datetime': '2024-05-${day}T10:00:00'}
      ]
    };
    final t = await open(tester, ComputerAction.downloadNew);
    await tester.tap(find.text(t.selectAll));
    await tester.pumpAndSettle();
    expect(find.text(t.saveN(0)), findsOne);
    await tester.tap(find.byType(CheckboxListTile).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.saveN(1)));
    await waitUntil(tester, () => db.listDives().isNotEmpty);
    expect(db.listDives().single.date, DateTime(2024, 5, 2, 10));
  });

  testWidgets('tells the weight and suit it repeated, and changes them',
      (tester) async {
    newDive(db, DateTime(2024, 4, 1), weight: 6, suit: 'Drysuit');
    answer = {
      'dives': [
        for (final day in ['02', '01'])
          {'fingerprint': day, 'datetime': '2024-05-${day}T10:00:00'}
      ]
    };
    final t = await open(tester, ComputerAction.downloadNew);
    await tester.tap(find.text(t.saveN(2)));
    await waitUntil(
        tester, () => find.text(t.gearRepeatedTitle).evaluate().isNotEmpty);
    expect(find.text('6 kg · Drysuit (2 dives)'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.gearChange));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, t.fieldWeightKg), '7');
    await tester.tap(find.text(t.save));
    await waitUntil(tester, () => db.listDives().first.weight == 7);
    expect([for (final d in db.listDives()) d.weight], [7, 7, 6]);
    expect(db.listDives().first.suit, 'Drysuit');
  });

  testWidgets('shows the error of the computer', (tester) async {
    answer = {'error': 'Device not found'};
    await open(tester, ComputerAction.downloadNew);
    expect(find.text('Device not found'), findsOneWidget);
  });

  testWidgets('without permission it says so and asks nothing', (tester) async {
    allowed = false;
    final t = await open(tester, ComputerAction.downloadNew);
    expect(find.text(t.btPermsMissing), findsOneWidget);
    expect(asked, isEmpty);
  });

  testWidgets('asks for location only where the scan needs it',
      (tester) async {
    final location = Permission.locationWhenInUse.value;
    await open(tester, ComputerAction.downloadNew);
    expect(requested, isNot(contains(location)));
    oldAndroid = true;
    await tester.pumpWidget(const SizedBox());
    await open(tester, ComputerAction.downloadNew);
    expect(requested, [location]);
  });

  testWidgets('with Bluetooth off it offers to turn it on', (tester) async {
    btOn = false;
    final t = await open(tester, ComputerAction.downloadNew);
    expect(find.text(t.btDisabled), findsOneWidget);
    expect(asked, isEmpty);
    await tester.tap(find.text(t.enableBluetooth));
    await waitUntil(tester, () => asked.isNotEmpty);
    expect(asked['address'], 'AA:BB');
  });
}
