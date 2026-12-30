/// Cross-device sync via Drive (layer 1): observable state
/// for the UI and triggers (open/return to the app, after editing, every ~2 min
/// and on exit). Decides with [decideSync]; never merges or overwrites silently.
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/services/drive/backup_worker.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/network.dart';
import 'package:pandive/core/services/drive/snapshot.dart';
import 'package:pandive/core/services/drive/sync_logic.dart';
import 'package:pandive/core/services/drive/sync_upload.dart';
import 'package:pandive/core/platform.dart';

enum SyncStatus {
  off, synced, syncing, pendingRemote, diverged, offline,
  manual, // mobile data with "WiFi only": doesn't sync by itself
  signedOut, // Google session missing or no longer valid
  error, // anything else: see [SyncController.lastError]
}

/// What the controller needs from the app.
class SyncHost {
  final Settings settings;

  /// The currently open DB.
  final DivemateDb? Function() db;

  /// Closes the DB, replaces it with the given content and reopens it.
  final Future<void> Function(List<int> bytes) replace;

  /// Whether it can be replaced without disturbing (no screen open on top of
  /// the main one).
  final bool Function() canAutoReplace;

  const SyncHost({
    required this.settings,
    required this.db,
    required this.replace,
    required this.canAutoReplace,
  });
}

/// Single instance (attached by AppRoot with [SyncController.attach]).
final syncController = SyncController();

class SyncController extends ChangeNotifier with WidgetsBindingObserver {
  static const _tickEvery = Duration(seconds: 20);
  static const _calmTicks = 6; // ~2 min
  static const _presenceEvery = Duration(minutes: 1);
  static const _presenceFresh = Duration(minutes: 5);

  SyncController([DriveBackupService? svc])
      : _svc = svc ?? DriveBackupService();

  final DriveBackupService _svc;
  SyncHost? _host; // null until AppRoot attaches it
  Settings? get _s => _host?.settings;
  DivemateDb? get _db => _host?.db();
  Timer? _timer;
  int _ticks = 0;
  String? _lastSeenStamp;
  int _quietTicks = 0; // consecutive ticks with the same local stamp
  bool _running = false;
  DateTime _lastPresence = DateTime(0);

  SyncStatus status = SyncStatus.off;
  DateTime? lastSync;
  String? lastError;
  DevicePresence? otherActive; // another device open < 5 min ago

  bool get enabled =>
      (_s?.syncEnabled ?? false) && _svc.available;

  /// Starts working for [host] (again after each DB reload).
  void attach(SyncHost host) {
    _host = host;
    if (_timer == null) {
      WidgetsBinding.instance.addObserver(this);
      _timer = Timer.periodic(_tickEvery, (_) => _onTick());
    }
  }

  /// Stops working: the host is going away, and its DB with it.
  void detach() {
    _host = null;
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  /// Sync is on but there's no Google session (on web, on each visit and every
  /// hour), and only a user tap can get one ([reconnect]). For the UI, listen to
  /// [sessionChanges] too.
  bool get needsReconnect =>
      enabled && (_svc.needsSignIn.value || status == SyncStatus.signedOut);

  /// Notifies when [needsReconnect] may have changed on its own.
  Listenable get sessionChanges => _svc.needsSignIn;

  /// Signs in again (on web call it straight from a tap, so the browser allows
  /// the popup) and syncs. Closed by the user: stays as it was.
  Future<void> reconnect({String browserDoneText = ''}) async {
    try {
      await _svc.signIn(browserDoneText: browserDoneText);
    } on DriveSignInCancelled {
      return;
    } catch (e) {
      return _failed(e);
    }
    await sync();
  }

  Future<void> setEnabled(bool v) async {
    await _s?.setSyncEnabled(v);
    if (v) {
      await sync(force: true); // user action: may download right away
    } else {
      _set(SyncStatus.off);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // On desktop "resumed" arrives on every focus change: don't repeat if we
    // just synced.
    final recent = lastSync != null &&
        DateTime.now().difference(lastSync!) < const Duration(seconds: 30);
    if (state == AppLifecycleState.resumed && !recent) sync(auto: true);
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      sync(allowDownload: false, auto: true); // upload what's pending as we leave
      // Android freezes the app in the background after a few seconds: if the
      // upload doesn't finish, WorkManager does it as soon as there's network.
      final stamp = _db?.lastWriteRaw;
      if (enabled && stamp != _s!.syncBaseStamp) {
        enqueueSyncUpload(wifiOnly: _s!.syncWifiOnly);
      }
    }
  }

  // Uploads after ~2 min without writes (debounce) and checks Drive every ~2 min.
  void _onTick() {
    if (!enabled || _running || status == SyncStatus.diverged) return;
    _ticks++;
    final stamp = _db?.lastWriteRaw;
    _quietTicks = stamp == _lastSeenStamp ? _quietTicks + 1 : 0;
    final pending = stamp != _s!.syncBaseStamp;
    // With something to upload, once nothing is written for a while: groups an
    // editing session (with pauses to look things up) into a single upload.
    // With nothing, looks for the other device's changes at the same pace.
    if (pending ? _quietTicks >= _calmTicks : _ticks % _calmTicks == 0) {
      sync(allowDownload: false, auto: true);
    }
    _lastSeenStamp = stamp;
  }

  /// One pass. If it needs to download and [allowDownload] (or [force]) allows it and
  /// it doesn't disturb, replaces the local DB; otherwise it stays pending. [auto]:
  /// launched by a trigger (not the user); with "WiFi only" and mobile data it
  /// does nothing (not even check) and marks sync as manual.
  Future<void> sync(
      {bool allowDownload = true, bool force = false, bool auto = false}) async {
    if (!enabled) return _set(SyncStatus.off);
    await _exclusive(() async {
      if (auto && _s!.syncWifiOnly && !await onUnmeteredNetwork()) {
        // keep important warnings already known
        if (status != SyncStatus.diverged &&
            status != SyncStatus.pendingRemote) {
          _set(SyncStatus.manual);
        }
        return;
      }
      _set(SyncStatus.syncing);
      await _s!.reload(); // the worker may have moved the base
      await _syncOnce(allowDownload, force);
    });
  }

  /// Runs [pass] unless another is running, and turns its failure into a status.
  Future<void> _exclusive(Future<void> Function() pass) async {
    if (_running) return;
    _running = true;
    try {
      await pass();
    } catch (e) {
      _failed(e);
    } finally {
      _running = false;
    }
  }

  void _failed(Object e) {
    lastError = '$e';
    _set(isSessionError(e)
        ? SyncStatus.signedOut
        : isOfflineError(e)
            ? SyncStatus.offline
            : SyncStatus.error);
  }

  Future<void> _syncOnce(bool allowDownload, bool force) async {
    final db = _db;
    if (db == null) return _set(SyncStatus.off);
    final remote = await _svc.remoteSync();
    await _presence();
    final stamp = db.lastWriteRaw;
    switch (decideSync(observeSync(_s!, db, remote))) {
      case SyncAction.none:
        _synced();
      case SyncAction.upload:
        await _upload(db, remote);
        _synced();
      case SyncAction.download:
        bool mayReplace() =>
            force || (allowDownload && _host!.canAutoReplace());
        if (!mayReplace()) return _set(SyncStatus.pendingRemote);
        await _download(remote, stamp, mayReplace);
      case SyncAction.diverged:
        _set(SyncStatus.diverged);
    }
  }

  /// Divergence: keep this version ([keepLocal]) or Drive's.
  /// The discarded one is saved as a timestamped backup.
  Future<void> resolve({required bool keepLocal}) => _exclusive(() async {
        _set(SyncStatus.syncing);
        final db = _db!;
        final remote = await _svc.remoteSync();
        // Deleted meanwhile: nothing to choose between.
        if (!remote.exists) return _syncOnce(false, false);
        if (keepLocal) {
          await _svc.uploadDiscarded(await _svc.downloadSync(remote));
          await _upload(db, remote);
          _synced();
        } else {
          final (mine, stamp) = await snapshotBytes(db);
          await _svc.uploadDiscarded(mine);
          await _download(remote, stamp, () => true);
        }
      });

  Future<void> _upload(DivemateDb db, RemoteSync remote) =>
      uploadSnapshot(_svc, _s!, db, remote);

  /// Replaces the local DB with Drive's. Everything that needs the network goes
  /// first, so a failure leaves the DB as it was. And since that takes a while,
  /// it's only replaced if meanwhile nobody wrote to it ([stamp]: what it had
  /// when deciding) and it [mayReplace] still.
  Future<void> _download(
      RemoteSync remote, String? stamp, bool Function() mayReplace) async {
    final bytes = await _svc.downloadSync(remote);
    await _svc.syncDocumentsDown();
    if (_db?.lastWriteRaw != stamp) return _set(SyncStatus.diverged);
    if (!mayReplace()) return _set(SyncStatus.pendingRemote);
    await _host!.replace(bytes);
    // The base stamp is that of the reopened DB (in case opening writes something).
    await _s!.setSyncBase(remote.md5, _db?.lastWriteRaw,
        fileId: remote.id);
    await saveBaseCopy(bytes);
    _synced();
  }

  Future<void> _presence() async {
    final now = DateTime.now();
    if (now.difference(_lastPresence) < _presenceEvery) return;
    _lastPresence = now;
    await _svc.writePresence(_s!.deviceId, deviceName);
    final others = await _svc.otherPresence(_s!.deviceId);
    others.sort((a, b) => b.time.compareTo(a.time));
    otherActive = others.isNotEmpty &&
            now.toUtc().difference(others.first.time) < _presenceFresh
        ? others.first
        : null;
  }

  /// Readable name of this device for presence.
  static String get deviceName => isAndroid
      ? 'Android'
      : isWeb
          ? 'Web'
          : '${Platform.operatingSystem} (${Platform.localHostname})';

  /// Local changes not on Drive yet (or a pass running): leaving the page
  /// now would lose them (web asks before closing).
  bool get hasUnsyncedChanges {
    if (!enabled) return false;
    return _running ||
        status == SyncStatus.diverged ||
        _db?.lastWriteRaw != _s!.syncBaseStamp;
  }

  void _synced() {
    lastSync = DateTime.now();
    lastError = null;
    _lastSeenStamp = _db?.lastWriteRaw;
    _set(SyncStatus.synced);
  }

  void _set(SyncStatus st) {
    status = st;
    notifyListeners();
  }
}
