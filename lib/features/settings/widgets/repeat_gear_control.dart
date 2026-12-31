/// Switch: whether new dives repeat the weight and suits of the last one.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/l10n/app_localizations.dart';

class RepeatGearControl extends StatefulWidget {
  final DivemateDb db;
  const RepeatGearControl({super.key, required this.db});

  @override
  State<RepeatGearControl> createState() => _RepeatGearControlState();
}

class _RepeatGearControlState extends State<RepeatGearControl> {
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return SwitchListTile(
      title: Text(t.repeatGear),
      subtitle: Text(t.repeatGearHint),
      value: widget.db.repeatsGear,
      onChanged: (on) => reportSaveErrors(context, () {
        widget.db.setRepeatsGear(on);
        setState(() {});
      }),
    );
  }
}
