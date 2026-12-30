// The cloud of the top bar.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';
import 'package:pandive/features/sync/widgets/sync_indicator.dart';
import 'package:pandive/features/sync/widgets/sync_sheet.dart';

import '../support/pump_screen.dart';

void main() {
  tearDown(() => syncController
    ..status = SyncStatus.off
    ..otherActive = null);

  Future<void> open(WidgetTester tester, SyncStatus status) async {
    syncController.status = status;
    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, const Scaffold(body: SyncIndicator()));
  }

  bool dot(WidgetTester tester) =>
      tester.widget<Badge>(find.byType(Badge)).isLabelVisible;

  testWidgets('hidden without sync; a tap opens the details', (tester) async {
    await open(tester, SyncStatus.off);
    expect(find.byType(IconButton), findsNothing);
    await open(tester, SyncStatus.synced);
    await tapOn(tester, find.byType(IconButton));
    expect(find.byType(SyncSheet), findsOne);
  });

  testWidgets('a dot calls for attention', (tester) async {
    await open(tester, SyncStatus.synced);
    expect(dot(tester), isFalse);
    await open(tester, SyncStatus.diverged);
    expect(dot(tester), isTrue);
    syncController.otherActive = DevicePresence('Web', DateTime.now());
    await open(tester, SyncStatus.synced);
    expect(dot(tester), isTrue);
  });
}
