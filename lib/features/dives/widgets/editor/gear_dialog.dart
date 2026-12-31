/// Dialog to set the weight, suit and undersuit of one or more dives at once.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/text/decimal.dart';
import 'package:pandive/core/widgets/dialogs/dialog_actions.dart';
import 'package:pandive/core/widgets/suggest_field.dart';
import 'package:pandive/features/dives/widgets/editor/dive_form.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Starts with what all of [gears] have in common, and hints at the fields where
/// they differ: left empty, those don't change. Returns the values before and
/// after, or null if cancelled.
Future<({DiveGear before, DiveGear after})?> showGearDialog(
    BuildContext context, List<DiveGear> gears,
    {required List<String> suits, required List<String> undersuits}) async {
  final before = DiveGear.common(gears);
  final after = await showDialog<DiveGear>(
    context: context,
    builder: (_) => _GearDialog(
        gears: gears, initial: before, suits: suits, undersuits: undersuits),
  );
  return after == null ? null : (before: before, after: after);
}

class _GearDialog extends StatefulWidget {
  final List<DiveGear> gears;
  final DiveGear initial;
  final List<String> suits, undersuits;
  const _GearDialog(
      {required this.gears,
      required this.initial,
      required this.suits,
      required this.undersuits});

  @override
  State<_GearDialog> createState() => _GearDialogState();
}

class _GearDialogState extends State<_GearDialog> {
  late final _c = DiveFormControllers(null)..gear = widget.initial;
  bool _badWeight = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String? _hint(Object? Function(DiveGear g) of) =>
      {for (final g in widget.gears) of(g)}.length > 1
          ? AppLocalizations.of(context).gearMixed
          : null;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final [cancel, save] = dialogActions(context, t.save, () => _c.gear);
    return AlertDialog(
      title: Text(t.gearEdit),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TextField(
              controller: _c.weight,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (v) => setState(() => _badWeight =
                  v.trim().isNotEmpty && parseDecimal(v) == null),
              decoration: InputDecoration(
                  labelText: t.fieldWeightKg,
                  hintText: _hint((g) => g.weight),
                  border: const OutlineInputBorder(),
                  isDense: true),
            ),
          ),
          SuggestField(
              controller: _c.suit,
              label: t.fieldSuit,
              hint: _hint((g) => g.suit),
              options: widget.suits),
          SuggestField(
              controller: _c.undersuit,
              label: t.fieldUndersuit,
              hint: _hint((g) => g.undersuit),
              options: widget.undersuits),
        ]),
      ),
      // An unreadable weight would be saved as none.
      actions: [
        cancel,
        if (_badWeight)
          FilledButton(onPressed: null, child: Text(t.save))
        else
          save,
      ],
    );
  }
}
