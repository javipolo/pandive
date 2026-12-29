/// Message that fills the screen: a big icon, the text and what can be done.
library;

import 'package:material_ui/material_ui.dart';

class CenteredMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final List<Widget> actions;
  const CenteredMessage(
      {super.key, required this.icon, required this.text, required this.actions});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            ...actions,
          ]),
        ),
      );
}
