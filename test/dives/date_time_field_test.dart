import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/features/dives/widgets/editor/date_time_field.dart';

import '../support/pump_screen.dart';

void main() {
  testWidgets('a new day keeps the time if its dialog is closed',
      (tester) async {
    final changes = <DateTime>[];
    await pumpScreen(
        tester,
        Scaffold(
            body: DateTimeField(
                value: DateTime(2024, 5, 9, 10, 35), onChanged: changes.add)));
    expect(find.textContaining('10:35'), findsOne);
    await tapOn(tester, find.byType(DateTimeField));
    await tapText(tester, 'Cancel');
    expect(changes, isEmpty);
    await tapOn(tester, find.byType(DateTimeField));
    await tapText(tester, '17');
    await tapText(tester, 'OK');
    await tapText(tester, 'Cancel');
    expect(changes, [DateTime(2024, 5, 17, 10, 35)]);
  }, variant: onLinux);
}
