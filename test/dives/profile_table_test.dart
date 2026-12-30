// Table of profile samples: columns with data only, and its CSV.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/export/profile_table.dart';
import 'package:pandive/features/dives/logic/export/sample_period.dart';
import 'package:pandive/l10n/app_localizations.dart';

void main() {
  final profile = DiveProfile(
    intervalSeconds: 10,
    timesMinutes: [0, 1 / 6, 2 / 6],
    depths: [0, 10.5, 12],
    temps: [null, 18.25, 17],
    ceiling: [0, 0, 0],
    ndl: [99, 60, 55],
    tts: [null, null, null],
  );
  const cyls = [Cylinder(o2: 32)];

  test('only columns with data; Spanish CSV with ; and decimal comma', () {
    final t = lookupAppLocalizations(const Locale('es'));
    final table = ProfileTable.of(profile, [null, 0, 1], cyls, t);
    expect(table.columns.map((c) => c.header),
        ['Prof. (m)', 'Temp. (°C)', 'NDL (min)', 'Gas']);
    expect(
        table.toCsv('es'),
        'Tiempo;Tiempo (s);Prof. (m);Temp. (°C);NDL (min);Gas\r\n'
        '0:00:00;0;0,0;;99;\r\n'
        '0:00:10;10;10,5;18,3;60;Nitrox EAN32\r\n'
        '0:00:20;20;12,0;17,0;55;Gas 2\r\n');
  });

  test('English CSV with , and decimal point', () {
    final t = lookupAppLocalizations(const Locale('en'));
    final csv = ProfileTable.of(profile, null, cyls, t).toCsv('en');
    expect(csv.split('\r\n')[2], '0:00:10,10,10.5,18.3,60');
  });

  test('times', () {
    expect(minSec(4510), '75:10');
    expect(hourMinSec(4510), '1:15:10');
  });

  test('thinned: one row of every step, the last kept, sparse carried', () {
    final t = lookupAppLocalizations(const Locale('en'));
    final p = DiveProfile(
      intervalSeconds: 10,
      timesMinutes: [for (var i = 0; i < 7; i++) i / 6],
      depths: [0, 5, 10, 12, 10, 5, 0],
      temps: [20, null, null, 18, null, 17, null],
      ndl: [99, 50, null, null, 40, 60, 99],
    );
    final table = ProfileTable.of(p, null, const [], t).every(3);
    expect(table.seconds, [0, 30, 60]);
    expect(table.columns[0].values, [0, 12, 0]);
    // Temperature: the latest reading since the previous row (17 at 50 s for
    // the last one). NDL null (in deco) is not filled in.
    expect(table.columns[1].values, [20, 18, 17]);
    final half = ProfileTable.of(p, null, const [], t).every(2);
    expect(half.seconds, [0, 20, 40, 60]);
    expect(half.columns[2].values, [99, null, 40, 99]);
    expect(thinnedCount(7, 3), 3);
    expect(thinnedCount(7, 2), 4);
    expect(thinnedCount(8, 2), 5);
    expect(thinnedCount(0, 2), 0);
  });

  test('periods offered: whole multiples of the interval, no repeats', () {
    final t = lookupAppLocalizations(const Locale('es'));
    expect(samplePeriodSteps(10), [2, 3, 6, 12, 30, 60]);
    expect(samplePeriodSteps(20), [2, 3, 6, 15, 30]);
    expect(samplePeriodSteps(0), isEmpty);
    expect(samplePeriodLabel(40, t), 'Cada 40 s');
    expect(samplePeriodLabel(120, t), 'Cada 2 min');
  });
}
