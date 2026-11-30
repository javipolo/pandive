/// Load screen card for people who already use PanDive: one button that
/// fetches their logbook from Google Drive. Spells out that PanDive does the
/// finding (users went to Drive themselves, not knowing what to pick).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/l10n/app_localizations.dart';

class DriveRestoreCard extends StatelessWidget {
  final bool busy;
  final VoidCallback onDrive;
  const DriveRestoreCard({super.key, required this.busy, required this.onDrive});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Card(
      color: cs.primaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(children: [
              Icon(Icons.cloud_sync_outlined, color: cs.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(t.driveRestoreTitle,
                    style: tt.titleMedium
                        ?.copyWith(color: cs.onPrimaryContainer)),
              ),
            ]),
            const SizedBox(height: 8),
            Text(t.driveRestoreBody,
                style: tt.bodyMedium?.copyWith(color: cs.onPrimaryContainer)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : onDrive,
                icon: const Icon(Icons.cloud_download_outlined),
                label: Text(t.openFromDrive, textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
