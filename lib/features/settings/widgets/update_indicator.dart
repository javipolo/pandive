/// App bar icon shown only while a newer release is available; opens About,
/// where it can be downloaded and installed.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/app_update.dart';
import 'package:pandive/features/settings/screens/about_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

class UpdateIndicator extends StatelessWidget {
  const UpdateIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppUpdate?>(
      valueListenable: availableUpdate,
      builder: (context, u, _) => u == null
          ? const SizedBox.shrink()
          : IconButton(
              icon: Badge(
                  smallSize: 8, child: const Icon(Icons.system_update)),
              tooltip: AppLocalizations.of(context).updateAvailable(u.version),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AboutScreen())),
            ),
    );
  }
}
