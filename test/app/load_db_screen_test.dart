// The first screen, with no logbook yet.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/load_db/screens/load_db_screen.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';
import '../support/wait_for.dart';

void main() {
  final t = AppLocalizationsEn();
  late Directory dir;
  late Settings settings;
  String? loaded;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('pandive_load');
    addTearDown(() => dir.deleteSync(recursive: true));
    loaded = null;
  });

  Future<void> open(WidgetTester tester, {DbLoadError? error}) async {
    useAppDir(dir);
    settings = (await tester.runAsync(() => testSettings(
        {'sync_enabled': true, 'sync_base_md5': 'old'})))!;
    await pumpScreen(
        tester,
        LoadDbScreen(
            settings: settings,
            error: error,
            errorDetail: 'disk I/O',
            onLoaded: (p) async => loaded = p));
  }

  testWidgets('a new logbook is empty and does not sync over the one on Drive',
      (tester) async {
    await open(tester);
    await tester.tap(find.text(t.createNewDb));
    await waitUntil(tester, () => loaded != null, settle: false);
    final db = DivemateDb.open(loaded!);
    addTearDown(db.close);
    expect(db.listDives(), isEmpty);
    expect(settings.syncEnabled, false);
  }, variant: onLinux);

  testWidgets('says why the last logbook did not open', (tester) async {
    await open(tester, error: DbLoadError.openFailed);
    expect(find.text(t.dbOpenFailed('disk I/O')), findsOne);
    await open(tester, error: DbLoadError.invalid);
    expect(find.text(t.invalidDb), findsOne);
  }, variant: onLinux);
}
