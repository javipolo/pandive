/// "New version available" card for the About screen. On Android it
/// downloads the release APK and opens the system installer; elsewhere (or
/// if the release has no APK) it opens the release page.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/apk_update_install.dart';
import 'package:pandive/core/services/app_update.dart';
import 'package:pandive/core/widgets/dialogs/import_progress.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/l10n/app_localizations.dart';

class UpdateCard extends StatefulWidget {
  final AppUpdate update;
  const UpdateCard({super.key, required this.update});

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  String? _apkPath; // already downloaded (retry after granting permission)

  bool get _canInstall => isAndroid && widget.update.apkUrl != null;

  String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  Future<void> _install() =>
      reportErrors(context, (t, e) => t.updateFailed('$e'), () async {
        final t = AppLocalizations.of(context);
        final messenger = ScaffoldMessenger.of(context);
        var path = _apkPath ?? '';
        if (path.isEmpty || !File(path).existsSync()) {
          path = await withProgressBar<String>(
            context,
            t.updateDownloading,
            (p) => downloadApk(widget.update.apkUrl!, onProgress: p),
            format: (d, total) =>
                total > 0 ? '${_mb(d)} / ${_mb(total)} MB' : '${_mb(d)} MB',
          );
          _apkPath = path;
        }
        if (await installApk(path) == ApkInstallResult.needsPermission) {
          messenger.showSnackBar(SnackBar(
              duration: const Duration(seconds: 8),
              content: Text(t.updateNeedsPermission)));
        }
      });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(children: [
              Icon(Icons.system_update, color: cs.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(t.updateAvailable(widget.update.version),
                    style: TextStyle(color: cs.onPrimaryContainer)),
              ),
            ]),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: _canInstall
                  ? FilledButton.icon(
                      icon: const Icon(Icons.download),
                      label: Text(t.updateInstall),
                      onPressed: _install,
                    )
                  : OutlinedButton.icon(
                      icon: const Icon(Icons.open_in_new),
                      label: Text(t.updateOpenRelease),
                      onPressed: () => launchUrl(
                          Uri.parse(widget.update.pageUrl),
                          mode: LaunchMode.externalApplication),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
