// Table of profile samples: columns with data only, and its CSV.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/profile_table.dart';
import 'package:pandive/l10n/app_localizations.dart';

void main() {
  const profile = DiveProfile(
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
}
