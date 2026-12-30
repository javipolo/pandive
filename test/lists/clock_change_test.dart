// Dates are wall-clock times: the night the clocks change must not move a dive
// an hour nor an expiry a day. Only proves something where clocks change
// (Europe, 29 March 2026).
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/document.dart';
import 'package:pandive/core/surface_interval.dart';
import 'package:pandive/features/dives/logic/adjust_time.dart';
import 'package:pandive/l10n/app_localizations_en.dart';

import '../support/new_dive.dart';
import '../support/pump_screen.dart';
import '../support/temp_logbook.dart';

void main() {
  DocStatus status(DateTime expiry, DateTime now) =>
      DiveDoc(id: 1, title: 'C', fileName: 'c', expires: true, expiryDate: expiry)
          .status(now);

  test('a document that expired yesterday is expired', () {
    expect(status(DateTime(2026, 3, 29), DateTime(2026, 3, 30, 9)),
        DocStatus.expired);
    expect(status(DateTime(2026, 3, 30), DateTime(2026, 3, 30, 9)),
        DocStatus.soon);
  });

  test('"soon" starts 30 days before, not 31', () {
    expect(status(DateTime(2026, 4, 1), DateTime(2026, 3, 1)), DocStatus.valid);
    expect(status(DateTime(2026, 4, 1), DateTime(2026, 3, 2)), DocStatus.soon);
  });

  test('surface intervals follow the clock, also when merging', () {
    final db = tempLogbook();
    final night = newDive(db, DateTime(2026, 3, 29, 1, 30), durationMin: 30);
    final next = newDive(db, DateTime(2026, 3, 29, 3, 10));
    expect(gapMinutes(db.getDive(night)!, db.getDive(next)!), 70);
    expect(() => db.mergeDives([night, next], maxGapMin: 60),
        throwsA(isA<MergeTooFarException>()));
  });

  testWidgets('moving dives three days keeps the time of all of them',
      (tester) async {
    final t = AppLocalizationsEn();
    final db = tempLogbook();
    newDive(db, DateTime(2026, 3, 27, 10));
    newDive(db, DateTime(2026, 4, 10, 10));
    bool? changed;
    await pumpAndGo(
        tester,
        (context) async =>
            changed = await adjustDivesTime(context, db, db.listDives()));
    await tapText(tester, t.continueLabel);
    await tapText(tester, '30');
    await tapText(tester, 'OK');
    await tapText(tester, 'OK');
    expect(changed, true);
    expect({for (final d in db.listDives()) d.date},
        {DateTime(2026, 3, 30, 10), DateTime(2026, 4, 13, 10)});
  });
}
