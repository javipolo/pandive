// What the user is told, and what the caller learns, when a write fails.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/widgets/run_logbook_tool.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/pump_screen.dart';

void main() {
  final t = AppLocalizationsEn();

  testWidgets('a write that fails is told, and the caller knows',
      (tester) async {
    final went = <bool>[];
    await pumpAndGo(tester, (c) async {
      went
        ..add(await reportSaveErrors(c, () {}))
        ..add(await reportSaveErrors(c, () => throw 'full'));
    });
    expect(went, [true, false]);
    expect(find.text(t.errorSave('full')), findsOne);
  });

  testWidgets('a tool tells how many rows it changed', (tester) async {
    int? n;
    await pumpAndGo(tester,
        (c) async => n = await runLogbookTool(c, () => 3, (t, n) => 'rows: $n'));
    expect(n, 3);
    expect(find.text('rows: 3'), findsOne);
  });

  testWidgets('a tool that fails closes its notice and changed nothing',
      (tester) async {
    int? n;
    await pumpAndGo(
        tester,
        (c) async => n = await runLogbookTool(
            c, () => throw 'full', (t, n) => 'rows: $n'));
    expect(n, 0);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(t.errorSave('full')), findsOne);
  });
}
