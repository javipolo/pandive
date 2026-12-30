// Gas switches: worked out from the samples and marked on the big chart.
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/dive_facts.dart';
import 'package:pandive/features/dives/screens/profile_fullscreen_screen.dart';
import 'package:pandive/features/dives/widgets/detail/gas_segments.dart';
import 'package:pandive/features/dives/widgets/detail/profile_chart.dart';

import '../support/pump_screen.dart';

void main() {
  const cylinders = [Cylinder(size: 12), Cylinder(size: 7, o2: 50)];

  List<(double, String)> changes(List<int?>? gases) => [
        for (final c in buildGasChanges(gases, [0, 1, 2, 3], cylinders, 'Air'))
          (c.timeMin, c.label),
      ];

  test('one per switch, named by cylinder and mix', () {
    expect(changes([0, 0, 1, 0]),
        [(0.0, '12L Air'), (2.0, '7L Nitrox EAN50'), (3.0, '12L Air')]);
    // Unknown samples don't count as a switch; a mix without cylinder is told.
    expect(changes([0, null, 0, 2]), [(0.0, '12L Air'), (3.0, 'Gas 3')]);
    expect(changes(null), isEmpty);
  });

  testWidgets('the enlarged chart marks them', (tester) async {
    final gas = buildGasChanges([0, 1, 1], [0, 1, 2], cylinders, 'Air');
    await pumpScreen(
        tester,
        ProfileFullscreenScreen(
          profile: DiveProfile(
              intervalSeconds: 60, timesMinutes: [0, 1, 2], depths: [0, 9, 0]),
          title: 'Medes',
          facts: const DiveFacts(),
          gasChanges: gas,
        ));
    expect(find.text('Medes'), findsOne);
    expect(tester.widget<ProfileChart>(find.byType(ProfileChart)).gasChanges,
        gas);
    expect(tester.takeException(), isNull);
  }, variant: onLinux);
}
