/// Downloads dives, lets you choose which to save and advances the fingerprint.
/// With [ComputerAction.markImported] it only reads the most recent one.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/services/dive_computer.dart';
import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/dialogs/import_progress.dart';
import 'package:pandive/features/dive_computer/logic/computer_action.dart';
import 'package:pandive/features/dive_computer/logic/download_items.dart';
import 'package:pandive/features/dive_computer/widgets/baseline_done.dart';
import 'package:pandive/features/dive_computer/widgets/download_progress.dart';
import 'package:pandive/features/dive_computer/widgets/download_result_list.dart';
import 'package:pandive/features/dive_computer/widgets/scan_widgets.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Opens the download screen for [action], asking first how many dives if it is
/// to recheck the recent ones.
Future<void> runComputerAction(BuildContext context, ComputerAction action,
    {required DivemateDb db,
    required Settings settings,
    required ScannedDevice device}) async {
  final count = action == ComputerAction.recheckRecent
      ? await askRecentDiveCount(context)
      : 0;
  if (count == null || !context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => DownloadScreen(
          device: device,
          db: db,
          settings: settings,
          action: action,
          recentCount: count)));
}

/// Why the download can't even start.
enum _Blocked implements Exception { noPermission, bluetoothOff, unsupported }

class DownloadScreen extends StatefulWidget {
  final ScannedDevice device;
  final DivemateDb db;
  final Settings settings;
  final ComputerAction action;
  final int recentCount; // how many dives [ComputerAction.recheckRecent] reads
  const DownloadScreen({
    super.key,
    required this.device,
    required this.db,
    required this.settings,
    this.action = ComputerAction.downloadNew,
    this.recentCount = 0,
  });
  @override
  State<DownloadScreen> createState() => _DownloadScreenState();
}

class _DownloadScreenState extends State<DownloadScreen> {
  final _svc = DiveComputerService();
  late Future<List<DownloadedDive>> _future;
  (String, String)? _model;
  StreamSubscription<double>? _progressSub;
  double _progress = 0;
  bool _saving = false;
  List<DownloadItem>? _items; // new from the device + pending
  List<DownloadedDive> _deviceDives = const []; // what the device returned
  int _existing = 0;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _progressSub = _svc.progress().listen(
        (p) => mounted ? setState(() => _progress = p) : null);
    _future = _download();
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    WakelockPlus.disable();
    super.dispose();
  }

  Future<List<DownloadedDive>> _download() async {
    // Asked here and not only when scanning: the saved computers travel with
    // the logbook, so this phone may never have scanned.
    if (!await _svc.requestBlePermissions()) throw _Blocked.noPermission;
    if (!await _svc.isBluetoothOn()) throw _Blocked.bluetoothOff;
    final m = _model ??= await _svc.matchModel(widget.device.name);
    if (m == null) throw _Blocked.unsupported;
    final id = widget.device.id;
    final dives = await _svc.download(
      vendor: m.$1,
      product: m.$2,
      address: id,
      fingerprint: widget.action.stopsAtLastDownload
          ? widget.db.fingerprintFor(id) ?? ''
          : '',
      maxDives: switch (widget.action) {
        ComputerAction.markImported => 1,
        ComputerAction.recheckRecent => widget.recentCount,
        ComputerAction.downloadNew || ComputerAction.downloadAll => 0,
      },
    );
    if (widget.action == ComputerAction.markImported && dives.isNotEmpty) {
      widget.db.setFingerprintFor(id, dives.first.fingerprint);
    }
    return dives;
  }

  void _retry() {
    final next = _download();
    setState(() {
      _future = next;
    });
  }

  Future<void> _enableBt() async {
    await _svc.requestEnableBluetooth();
    if (mounted) _retry();
  }

  Future<void> _save(Set<String> selected) async {
    setState(() => _saving = true);
    final t = AppLocalizations.of(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final m = _model;
    final computer = m != null ? '${m.$1} ${m.$2}' : null;
    final int added;
    try {
      added = await withProgressBar(
        context,
        title: t.saving,
        (p) => applyDownloadSelection(
          db: widget.db, deviceId: widget.device.id, items: _items!,
          selected: selected, deviceDives: _deviceDives, computer: computer,
          onProgress: p,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(t.errorSave('$e'))));
      return;
    }
    showImportedDives(nav);
    messenger.showSnackBar(SnackBar(content: Text(t.savedNew(added))));
  }

  // By default: new ones ticked, pending ones unticked.
  Set<String> get _defaultSel =>
      {for (final it in _items!) if (!it.pending) it.dive.fingerprint};

  String _errorText(AppLocalizations t, Object e) => switch (e) {
        _Blocked.noPermission => t.btPermsMissing,
        _Blocked.bluetoothOff => t.btDisabled,
        _Blocked.unsupported => t.computerNotSupported,
        _ => '$e',
      };

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final m = _model;
    final name = m != null ? '${m.$1} ${m.$2}' : widget.device.name;
    final prefix = switch (widget.action) {
      ComputerAction.recheckRecent => t.sync,
      ComputerAction.markImported => t.markPrefix,
      ComputerAction.downloadNew ||
      ComputerAction.downloadAll =>
        t.downloadPrefix,
    };
    return Scaffold(
      appBar: AppBar(title: Text('$prefix · $name')),
      body: FutureBuilder<List<DownloadedDive>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return DownloadProgress(progress: _progress);
          }
          if (snap.error case final e?) {
            return ScanErrorView(
                message: _errorText(t, e),
                onRetry: _retry,
                onEnableBt: e == _Blocked.bluetoothOff ? _enableBt : null);
          }
          if (widget.action == ComputerAction.markImported) {
            return BaselineDone(onDone: () => Navigator.of(context).pop());
          }
          return _list(snap.requireData);
        },
      ),
    );
  }

  Widget _list(List<DownloadedDive> dives) {
    if (_items == null) {
      _deviceDives = dives;
      final r = buildDownloadItems(widget.db, widget.device.id, dives);
      _items = r.items;
      _existing = r.existing;
    }
    return DownloadResultList(
      items: _items!,
      existing: _existing,
      saving: _saving,
      initialSelected: _defaultSel,
      onSave: _save,
    );
  }
}
