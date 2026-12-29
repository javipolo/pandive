/// Simple one-field text dialogs: a name, or a whole number.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

/// Asks for a name. Returns it trimmed, or null if cancelled.
Future<String?> nameDialog(
  BuildContext context,
  String title, {
  String initial = '',
  String? confirmLabel,
}) async {
  final text = await showDialog<String>(
    context: context,
    builder: (_) => _TextDialog(
      title: title,
      initial: initial,
      confirmLabel: confirmLabel,
      decoration:
          InputDecoration(labelText: AppLocalizations.of(context).name),
    ),
  );
  return text?.trim();
}

/// Asks for a whole number. Null if cancelled or left empty.
Future<int?> numberDialog(
  BuildContext context,
  String title, {
  required int initial,
  String? helperText,
}) async {
  final text = await showDialog<String>(
    context: context,
    builder: (_) => _TextDialog(
      title: title,
      initial: '$initial',
      digitsOnly: true,
      decoration: InputDecoration(helperText: helperText),
    ),
  );
  return int.tryParse(text ?? '');
}

/// Owns its controller, which must live until the closing animation ends (after
/// `showDialog` has returned).
class _TextDialog extends StatefulWidget {
  final String title;
  final String initial;
  final String? confirmLabel;
  final bool digitsOnly;
  final InputDecoration decoration;
  const _TextDialog({
    required this.title,
    required this.initial,
    required this.decoration,
    this.confirmLabel,
    this.digitsOnly = false,
  });

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: widget.digitsOnly ? TextInputType.number : null,
        inputFormatters: [
          if (widget.digitsOnly) FilteringTextInputFormatter.digitsOnly,
        ],
        decoration: widget.decoration,
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(
            onPressed: () => Navigator.pop(context, _text.text),
            child: Text(widget.confirmLabel ?? t.save)),
      ],
    );
  }
}
