/// One-line strip at the bottom of the web version, only while the logbook
/// lives just in the browser (no Drive sync): clearing the site data would
/// delete it. The ✕ hides it for good. With sync on nothing is shown; the
/// page itself asks before closing with unsynced changes.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/sync_controller.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/l10n/app_localizations.dart';

class WebPreviewBanner extends StatelessWidget {
  const WebPreviewBanner({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([syncController, settings]),
      builder: (context, _) {
        if (syncController.enabled || settings.webNoticeDismissed) {
          return const SizedBox.shrink();
        }
        final cs = Theme.of(context).colorScheme;
        final style = Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(color: cs.onTertiaryContainer);
        return Material(
          color: cs.tertiaryContainer,
          child: SafeArea(
            top: false,
            child: Row(children: [
              const SizedBox(width: 12),
              Icon(Icons.info_outline, size: 14, color: style?.color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).webPreviewBanner,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              IconButton(
                icon: Icon(Icons.close, size: 16, color: style?.color),
                visualDensity: VisualDensity.compact,
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: settings.dismissWebNotice,
              ),
            ]),
          ),
        );
      },
    );
  }
}
