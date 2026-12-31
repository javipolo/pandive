/// Text field that also offers the values used before, in a sheet.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/widgets/dialogs/choice_sheet.dart';

class SuggestField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final List<String> options;

  const SuggestField({
    super.key,
    required this.controller,
    required this.label,
    required this.options,
    this.hint,
  });

  Future<void> _pick(BuildContext context) async {
    final value = await showChoiceSheet<String>(
        context, [for (final o in options) Choice(Icons.history, o, o)],
        title: label);
    if (value != null) controller.text = value;
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: options.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.arrow_drop_down),
                    tooltip: label,
                    onPressed: () => _pick(context)),
          ),
        ),
      );
}
