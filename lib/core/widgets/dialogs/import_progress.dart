/// Modal dialog with a progress bar for long imports (Subsurface,
/// SSI…). The task must yield the thread now and then (await) so the
/// bar advances and Android doesn't show "app not responding".
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Runs [task] with the dialog open; [task] reports (done, total).
/// [label] is its title; [format] turns (done, total) into the
/// text under the bar (default "done / total").
Future<T> withProgressBar<T>(BuildContext context, String label,
    Future<T> Function(void Function(int done, int total) onProgress) task,
    {String Function(int done, int total)? format}) async {
  final nav = Navigator.of(context, rootNavigator: true);
  final progress = ValueNotifier<(int, int)>((0, 0));
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        PopScope(
            canPop: false, child: _ProgressDialog(progress, label, format)),
  );
  try {
    await WidgetsBinding.instance.endOfFrame; // so it shows before starting
    return await task((d, t) => progress.value = (d, t));
  } finally {
    if (nav.canPop()) nav.pop();
    progress.dispose();
  }
}

class _ProgressDialog extends StatelessWidget {
  final ValueListenable<(int, int)> progress;
  final String label;
  final String Function(int done, int total)? format;
  const _ProgressDialog(this.progress, this.label, this.format);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(label),
      content: ValueListenableBuilder<(int, int)>(
        valueListenable: progress,
        builder: (context, v, _) {
          final (done, total) = v;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: total > 0 ? done / total : null),
              const SizedBox(height: 12),
              Text(format?.call(done, total) ??
                  (total > 0 ? '$done / $total' : '…')),
            ],
          );
        },
      ),
    );
  }
}
