/// Buddy row: avatar, name, dive count and menu (rename/delete).
/// Tap to see their dives; in selection mode it toggles and shows a check.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/widgets/rename_delete_menu.dart';
import 'package:pandive/l10n/app_localizations.dart';

class BuddyTile extends StatelessWidget {
  final Buddy buddy;
  final bool selected;
  final bool selectMode;
  final VoidCallback onOpen;
  final VoidCallback onToggle;
  final VoidCallback onLongPress;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  const BuddyTile({
    super.key,
    required this.buddy,
    required this.selected,
    required this.selectMode,
    required this.onOpen,
    required this.onToggle,
    required this.onLongPress,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ListTile(
      selected: selected,
      leading: selected
          ? const CircleAvatar(child: Icon(Icons.check))
          : CircleAvatar(
              child: Text(
                  buddy.name.isNotEmpty ? buddy.name[0].toUpperCase() : '?')),
      title: Text(buddy.name),
      subtitle: Text(t.diveCountLabel(buddy.diveCount)),
      onLongPress: onLongPress,
      onTap: selectMode ? onToggle : onOpen,
      trailing: selectMode
          ? null
          : RenameDeleteMenu(onRename: onRename, onDelete: onDelete),
    );
  }
}
