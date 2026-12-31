// What the sync sheet says and offers in each state.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';
import 'package:pandive/features/sync/widgets/sync_sheet.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';

void main() {
  final t = AppLocalizationsEn();
  tearDown(() => syncController
    ..status = SyncStatus.off
    ..lastError = null
    ..otherActive = null);

  Future<void> open(WidgetTester tester, SyncStatus status) async {
    syncController.status = status;
    await pumpScreen(tester, const Scaffold(body: SyncSheet()));
  }

  testWidgets('two versions: only offers choosing which to keep',
      (tester) async {
    await open(tester, SyncStatus.diverged);
    expect(find.text(t.syncDivergedExplain), findsOne);
    expect(find.text(t.syncKeepLocal), findsOne);
    expect(find.text(t.syncKeepRemote), findsOne);
    expect(find.text(t.syncNow), findsNothing);
  });

  testWidgets('changes waiting on Drive: offers to apply them',
      (tester) async {
    await open(tester, SyncStatus.pendingRemote);
    expect(find.text(t.syncApplyRemote), findsOne);
  });

  testWidgets('while syncing the button waits', (tester) async {
    await open(tester, SyncStatus.syncing);
    expect(tester.widget<ButtonStyleButton>(find.byType(FilledButton)).enabled,
        false);
  });

  testWidgets('tells the error and the other device that is open',
      (tester) async {
    syncController
      ..lastError = 'quota'
      ..otherActive = DevicePresence('Android',
          DateTime.now().toUtc().subtract(const Duration(minutes: 2)));
    await open(tester, SyncStatus.error);
    expect(find.text(t.driveError('quota')), findsOne);
    expect(find.text(t.syncOtherActive('Android', 2)), findsOne);
  });

  test('every state but "off" has its text', () {
    for (final s in SyncStatus.values) {
      expect(syncStatusText(t, s).isEmpty, s == SyncStatus.off, reason: '$s');
    }
  });
}
