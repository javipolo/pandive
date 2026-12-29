/// Selection mode of a list: a long press starts it, tapping ticks and unticks,
/// and it ends when nothing is left ticked. Goes with [SelectionBar].
library;

import 'package:material_ui/material_ui.dart';

/// Ticks all of [ids], or unticks them if they already are.
void toggleAllIn(Set<int> ticked, Iterable<int> ids) =>
    ids.every(ticked.contains) ? ticked.removeAll(ids) : ticked.addAll(ids);

mixin MultiSelect<T extends StatefulWidget> on State<T> {
  /// What is ticked: ids, or whatever int identifies a row in that list.
  final Set<int> selected = {};
  bool _selecting = false;

  bool get selecting => _selecting;

  /// Called when the mode starts or ends (inside setState).
  void onSelectingChanged(bool selecting) {}

  bool allSelected(Iterable<int> ids) =>
      ids.isNotEmpty && ids.every(selected.contains);

  void startSelecting(int id) => _change(() => selected.add(id));

  void toggleSelected(int id) => _change(() {
        if (!selected.remove(id)) selected.add(id);
      });

  /// Ticks all of [ids], or unticks them if they already are.
  void toggleAll(Iterable<int> ids) => _change(() =>
      toggleAllIn(selected, ids));

  void clearSelection() => _change(selected.clear);

  void _change(VoidCallback edit) {
    if (!mounted) return; // the actions end the mode after an await
    setState(() {
      edit();
      if (_selecting == selected.isNotEmpty) return;
      _selecting = selected.isNotEmpty;
      onSelectingChanged(_selecting);
    });
  }
}
