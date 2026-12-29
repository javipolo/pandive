/// "⋮" menu of a row with rename and delete.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

enum _Action { rename, delete }

class RenameDeleteMenu extends StatelessWidget {
  final VoidCallback onRename;
  final VoidCallback onDelete;
  const RenameDeleteMenu(
      {super.key, required this.onRename, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return PopupMenuButton<_Action>(
      onSelected: (a) => switch (a) {
        _Action.rename => onRename(),
        _Action.delete => onDelete(),
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: _Action.rename, child: Text(t.rename)),
        PopupMenuItem(value: _Action.delete, child: Text(t.delete)),
      ],
    );
  }
}
