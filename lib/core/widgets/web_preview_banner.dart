/// Small strip at the top of the web version:
/// - sync on but no Google token (new visit or expired after ~1 h): a
///   Reconnect button in red, one tap and the popup closes by itself;
/// - sync off: the logbook lives only in the browser (clearing the site data
///   deletes it); the ✕ hides it for good.
/// Otherwise nothing; the page itself asks before closing with unsynced
/// changes.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/drive/drive_web_session.dart';
import 'package:pandive/core/services/drive/sync_controller.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/l10n/app_localizations.dart';

class WebPreviewBanner extends StatelessWidget {
  const WebPreviewBanner({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    // The strip sits above the Navigator (MaterialApp.builder), so there's no
    // Overlay for the buttons' tooltips: without its own one the build throws
    // and the whole page turns grey.
    return Overlay.wrap(child: _content());
  }

  Widget _content() {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [syncController, settings, DriveWebSession.connected]),
      builder: (context, _) {
        final t = AppLocalizations.of(context);
        if (syncController.needsReconnect) {
          return _Strip(
            error: true,
            icon: Icons.cloud_off_outlined,
            text: t.webDriveReconnect,
            action: TextButton(
              onPressed: syncController.reconnect,
              child: Text(t.webReconnect),
            ),
          );
        }
        if (syncController.enabled || settings.webNoticeDismissed) return const SizedBox.shrink();
        return _Strip(
          icon: Icons.info_outline,
          text: t.webPreviewBanner,
          action: IconButton(
            icon: const Icon(Icons.close, size: 16),
            visualDensity: VisualDensity.compact,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: settings.dismissWebNotice,
          ),
        );
      },
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({
    required this.icon,
    required this.text,
    required this.action,
    this.error = false,
  });

  final bool error; // red: something needs doing
  final IconData icon;
  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = error ? cs.onErrorContainer : cs.onTertiaryContainer;
    return Material(
      color: error ? cs.errorContainer : cs.tertiaryContainer,
      child: SafeArea(
        bottom: false,
        child: IconTheme(
          data: IconThemeData(color: fg),
          child: Row(children: [
            const SizedBox(width: 12),
            Icon(icon, size: 14),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: fg),
              ),
            ),
            TextButtonTheme(
              data: TextButtonThemeData(
                  style: TextButton.styleFrom(foregroundColor: fg)),
              child: action,
            ),
          ]),
        ),
      ),
    );
  }
}
