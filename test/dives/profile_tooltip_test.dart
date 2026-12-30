import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/widgets/detail/profile_chart_axes.dart';

void main() {
  test('says what the dive has at that sample', () {
    final p = DiveProfile(
      intervalSeconds: 60,
      timesMinutes: [0, 1, 2],
      depths: [0, 10, 20],
      temps: [null, 18, null],
      ceiling: [0, 0, 3],
      ndl: [null, 120, null],
      tts: [null, null, 7],
      ppo2: [null, null, 1.2],
      pressure: [200, null, 150],
    );
    String at(int i) {
      final b = LineChartBarData(
          spots: [for (var k = 0; k < 3; k++) FlSpot(k.toDouble(), 0)]);
      return profileTooltip(p, [0, 10, 30])
          .getTooltipItems([LineBarSpot(b, 0, b.spots[i])])
          .single!
          .text;
    }

    expect(at(0), '0 min\n0.0 m\n∅ 0.0 m\n200 bar');
    expect(at(1), '1 min\n10.0 m\n18.0 °C\n∅ 5.0 m\nNDL 99+ min');
    expect(at(2),
        '2 min\n20.0 m\n∅ 10.0 m\nTTS 7 min\n⬆ 3 m\nppO₂ 1.20\n150 bar');
  });

  test('a series with fewer values than samples is refused', () {
    expect(
        () => DiveProfile(
            intervalSeconds: 60,
            timesMinutes: [0, 1],
            depths: [0, 10],
            temps: [18]),
        throwsArgumentError);
  });
}
