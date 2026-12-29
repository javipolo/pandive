/// BLE scan screen widgets: device row and error view.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/dive_computer.dart';
import 'package:pandive/features/dive_computer/logic/computer_action.dart';
import 'package:pandive/l10n/app_localizations.dart';

class ScannedDeviceTile extends StatelessWidget {
  final ScannedDevice device;
  final VoidCallback onTap;
  /// false: libdivecomputer doesn't recognise it; null: not checked yet.
  final bool? supported;
  const ScannedDeviceTile(
      {super.key, required this.device, required this.onTap, this.supported});

  @override
  Widget build(BuildContext context) {
    final d = device;
    final t = AppLocalizations.of(context);
    final unsupported = supported == false;
    final dive = d.likely && !unsupported;
    return ListTile(
      leading: Icon(
        d.likely ? Icons.scuba_diving : Icons.bluetooth,
        color: dive ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(d.name),
      subtitle: Text(unsupported
          ? t.computerNotSupported
          : '${d.id}   ·   ${d.rssi} dBm'),
      trailing: dive ? Chip(label: Text(t.diveChip)) : null,
      onTap: onTap,
    );
  }
}

/// Shown when tapping a computer libdivecomputer doesn't recognise.
Future<void> showComputerNotSupported(BuildContext context, String name) {
  final t = AppLocalizations.of(context);
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(name),
      content: Text(t.computerNotSupported),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(c),
            child: Text(MaterialLocalizations.of(c).okButtonLabel)),
      ],
    ),
  );
}

/// Action sheet when tapping a computer (null if cancelled).
Future<ComputerAction?> showDiveComputerActionSheet(BuildContext context) {
  final t = AppLocalizations.of(context);
  return showModalBottomSheet<ComputerAction>(
    context: context,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.download),
          title: Text(t.actionDownload),
          subtitle: Text(t.actionDownloadSub),
          onTap: () => Navigator.pop(context, ComputerAction.downloadNew),
        ),
        ListTile(
          leading: const Icon(Icons.history),
          title: Text(t.sync),
          subtitle: Text(t.syncSub),
          onTap: () => Navigator.pop(context, ComputerAction.recheckRecent),
        ),
        ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: Text(t.actionMarkImported),
          subtitle: Text(t.actionMarkImportedSub),
          onTap: () => Navigator.pop(context, ComputerAction.markImported),
        ),
      ]),
    ),
  );
}

/// Asks how many of the most recent dives to download.
Future<int?> askRecentDiveCount(BuildContext context) {
  final t = AppLocalizations.of(context);
  var n = 5;
  return showDialog<int>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (c, setDlg) => AlertDialog(
        title: Text(t.sync),
        content: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
              icon: const Icon(Icons.remove),
              onPressed: () => setDlg(() => n = (n - 1).clamp(1, 50))),
          Text('$n', style: Theme.of(c).textTheme.titleLarge),
          IconButton(
              icon: const Icon(Icons.add),
              onPressed: () => setDlg(() => n = (n + 1).clamp(1, 50))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(t.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(c, n), child: Text(t.sync)),
        ],
      ),
    ),
  );
}

/// Asks whether to save the newly scanned computer (checkbox ticked by
/// default). Returns true=save, false=don't save, null=cancel.
Future<bool?> showSaveComputerDialog(BuildContext context, String name) {
  final t = AppLocalizations.of(context);
  var save = true;
  return showDialog<bool>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (c, setDlg) => AlertDialog(
        title: Text(name),
        content: CheckboxListTile(
          value: save,
          onChanged: (v) => setDlg(() => save = v ?? false),
          contentPadding: EdgeInsets.zero,
          title: Text(t.saveComputer),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(t.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(c, save),
              child: Text(t.continueLabel)),
        ],
      ),
    ),
  );
}

class ScanErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback? onEnableBt; // if given, shows "Enable Bluetooth"
  const ScanErrorView(
      {super.key, required this.message, required this.onRetry, this.onEnableBt});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.bluetooth_disabled, size: 56),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (onEnableBt != null)
              FilledButton.icon(
                  onPressed: onEnableBt,
                  icon: const Icon(Icons.bluetooth),
                  label: Text(t.enableBluetooth)),
            OutlinedButton(onPressed: onRetry, child: Text(t.retry)),
          ],
        ),
      ),
    );
  }
}
