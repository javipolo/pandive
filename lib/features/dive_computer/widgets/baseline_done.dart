/// "Mark as already imported" confirmation.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/widgets/centered_message.dart';
import 'package:pandive/l10n/app_localizations.dart';

class BaselineDone extends StatelessWidget {
  final VoidCallback onDone;
  const BaselineDone({super.key, required this.onDone});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return CenteredMessage(
      icon: Icons.check_circle_outline,
      text: t.baselineDone,
      actions: [FilledButton(onPressed: onDone, child: Text(t.done))],
    );
  }
}
