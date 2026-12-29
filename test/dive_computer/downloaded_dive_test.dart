// The JSON that the native code (Kotlin / C) hands over for each dive.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';

DownloadedDive parse(String json) =>
    DownloadedDive.fromJson(jsonDecode(json) as Map<String, dynamic>);

void main() {
  test('a complete dive: every value of a sample goes to its field', () {
    final d = parse('''
{"fingerprint":"cafe","datetime":"2025-06-01T10:30:00","divetime":3000,
 "maxdepth":41.5,"avgdepth":18,"tempmin":14.5,
 "gasmixes":[{"o2":0.21,"he":0},{"o2":0.18,"he":0.45}],
 "samples":[[10000,20.5,18,30,null,0,1,1.2,15,180.5,42],
            [20000,40,17.5,null,12,6,null,null,null,null,null]]}''');
    expect(d.fingerprint, 'cafe');
    expect(d.datetime, DateTime(2025, 6, 1, 10, 30));
    expect((d.divetimeSec, d.maxDepth, d.avgDepth, d.tempMin),
        (3000, 41.5, 18.0, 14.5));
    expect([for (final g in d.gasmixes) (g.o2, g.he)], [(0.21, 0), (0.18, 0.45)]);
    final [a, b] = d.samples;
    expect((a.timeMs, a.depth, a.temp, a.ndl, a.tts, a.ceiling),
        (10000, 20.5, 18.0, 30, null, 0.0));
    expect((a.gasIndex, a.ppo2, a.cns, a.pressure, a.rbt),
        (1, 1.2, 15.0, 180.5, 42));
    expect((b.timeMs, b.depth, b.temp, b.ndl, b.tts, b.ceiling),
        (20000, 40.0, 17.5, null, 12, 6.0));
    expect((b.gasIndex, b.ppo2, b.cns, b.pressure, b.rbt),
        (null, null, null, null, null));
  });

  test('what the computer lacks is null or empty; short samples are fine', () {
    final d = parse('{"fingerprint":"x","samples":[[0,1,null]]}');
    expect(d.datetime, isNull);
    expect(d.maxDepth, isNull);
    expect(d.gasmixes, isEmpty);
    expect(d.samples.single.temp, isNull);
    expect(d.samples.single.ceiling, 0);
    expect(parse('{}').samples, isEmpty);
  });

  test('toJson and back (the cache of dives not saved yet)', () {
    final json = {
      'fingerprint': 'cafe',
      'datetime': '2025-06-01T10:30:00.000',
      'divetime': 60,
      'maxdepth': 10.0,
      'avgdepth': 5.0,
      'tempmin': 18.0,
      'gasmixes': [
        {'o2': 0.32, 'he': 0.0},
      ],
      'samples': [
        [0, 5.0, 18.0, 99, null, 0.0, 0, 0.5, 1.0, 200.0, 50],
      ],
    };
    expect(DownloadedDive.fromJson(json).toJson(), json);
  });
}
