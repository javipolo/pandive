/// Google Drive backup: connect account, manual backup, toggle
/// for daily automatic backup and access to restore. On web only the account
/// and sync (no files on disk to back up or restore into).
library;


import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/drive/backup_worker.dart';
import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/drive_error_text.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/backup/widgets/restore_list.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:pandive/core/platform.dart';

class BackupScreen extends StatefulWidget {
  final Settings settings;
  /// Replaces the content of the open logbook (restoring a backup).
  final Future<void> Function(List<int> bytes) onReplaceContent;
  const BackupScreen(
      {super.key, required this.settings, required this.onReplaceContent});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _svc = DriveBackupService();
  bool _busy = false;

  bool _connecting = true; // silently reconnecting on open

  @override
  void initState() {
    super.initState();
    _reconnect();
  }

  Future<void> _reconnect() async {
    try {
      await _svc.signInSilently();
    } catch (e, stack) {
      debugPrint('Drive backup screen: $e\n$stack');
      // The stored session can't be read (e.g. no keyring on Linux).
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(driveErrorText(AppLocalizations.of(context), e))));
    }
    if (mounted) setState(() => _connecting = false);
  }

  Future<void> _backupNow() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final t = AppLocalizations.of(context);
    var msg = t.backupDone;
    try {
      await _svc.backupNow(widget.settings);
    } catch (e, stack) {
      debugPrint('Drive backup screen: $e\n$stack');
      msg = '${t.backupFailed}. ${driveErrorText(t, e)}';
    }
    messenger.showSnackBar(SnackBar(content: Text(msg)));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleAccount() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final t = AppLocalizations.of(context);
    try {
      if (_svc.connected) {
        await _svc.signOut();
        await widget.settings.setAutoBackup(false);
        await cancelAutoBackup();
        await syncController.setEnabled(false);
      } else if (!_svc.available) {
        messenger.showSnackBar(SnackBar(content: Text(t.driveNotConfigured)));
      } else {
        await _svc.signIn(doneText: t.oauthBrowserDone);
        // On connect, enable automatic backup by default (not on web).
        if (!isWeb) {
          await widget.settings.setAutoBackup(true);
          await registerAutoBackup(wifiOnly: widget.settings.backupWifiOnly);
        }
      }
    } on DriveSignInCancelled {
      // Their choice: it stays disconnected.
    } catch (e, stack) {
      debugPrint('Drive backup screen: $e\n$stack');
      messenger.showSnackBar(SnackBar(content: Text(driveErrorText(t, e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  // Changes the network constraint of the periodic task (if active).
  Future<void> _toggleBackupWifi(bool v) async {
    await widget.settings.setBackupWifiOnly(v);
    if (widget.settings.autoBackup) await registerAutoBackup(wifiOnly: v);
    if (mounted) setState(() {});
  }

  Future<void> _toggleAutoBackup(bool v) async {
    await widget.settings.setAutoBackup(v);
    await (v
        ? registerAutoBackup(wifiOnly: widget.settings.backupWifiOnly)
        : cancelAutoBackup());
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final connected = _svc.connected;
    return Scaffold(
      appBar: AppBar(title: Text(t.backupDrive)),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.account_circle),
            title: Text(connected
                ? (_svc.email ?? '')
                : (_connecting ? t.connecting : t.notConnected)),
            trailing: (_busy || _connecting)
                ? const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : TextButton(
                    onPressed: _toggleAccount,
                    child: Text(connected ? t.disconnect : t.connectAccount),
                  ),
          ),
          // Web: no WorkManager, no files to back up: account + sync only.
          if (!isWeb) ...[
            const Divider(),
            // WorkManager only exists on Android: on desktop, just a notice.
            if (isAndroid)
              SwitchListTile(
                title: Text(t.autoBackupDaily),
                subtitle: Text(t.autoBackupHint),
                value: widget.settings.autoBackup,
                onChanged: connected ? _toggleAutoBackup : null,
              )
            else
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(t.autoBackupAndroidOnly),
              ),
            SwitchListTile(
              title: Text(t.backupWifiOnly),
              subtitle: Text(t.backupWifiOnlyHint),
              value: widget.settings.backupWifiOnly,
              onChanged: connected ? _toggleBackupWifi : null,
            ),
            const Divider(),
          ] else
            const Divider(),
          SwitchListTile(
            title: Text(t.syncToggle),
            subtitle: Text(t.syncToggleHint),
            value: widget.settings.syncEnabled,
            onChanged: connected
                ? (v) async {
                    await syncController.setEnabled(v);
                    if (mounted) setState(() {});
                  }
                : null,
          ),
          if (!isWeb) ...[
            SwitchListTile(
              title: Text(t.syncWifiOnly),
              subtitle: Text(t.syncWifiOnlyHint),
              value: widget.settings.syncWifiOnly,
              onChanged: connected && widget.settings.syncEnabled
                  ? (v) async {
                      await widget.settings.setSyncWifiOnly(v);
                      if (mounted) setState(() {});
                    }
                  : null,
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: Text(t.backupNow),
              enabled: connected && !_busy,
              onTap: _backupNow,
            ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: Text(t.restore),
              enabled: connected && !_busy,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => RestoreList(
                    svc: _svc,
                    settings: widget.settings,
                    onReplaceContent: widget.onReplaceContent),
              )),
            ),
          ],
        ],
      ),
    );
  }
}
