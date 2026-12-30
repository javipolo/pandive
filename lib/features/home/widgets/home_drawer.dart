/// Side (hamburger) menu with the sections not in the bottom
/// bar: tags, equipment, statistics, tools, backup and settings.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/platform.dart';
import 'package:pandive/core/services/app_update.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/features/backup/screens/backup_screen.dart';
import 'package:pandive/features/documents/screens/documents_screen.dart';
import 'package:pandive/features/settings/screens/about_screen.dart';
import 'package:pandive/features/settings/screens/settings_screen.dart';
import 'package:pandive/features/tools/screens/tools_screen.dart';
import 'package:pandive/features/trips/screens/trips_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

class HomeDrawer extends StatelessWidget {
  final HomeSection selected;
  final ValueChanged<HomeSection> onSelected;
  final DivemateDb db;
  final Settings settings;
  final Future<void> Function(List<int> bytes) onReplaceContent;
  final VoidCallback onChangeDb;
  const HomeDrawer({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.db,
    required this.settings,
    required this.onReplaceContent,
    required this.onChangeDb,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Drawer(
      child: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              width: double.infinity,
              color: cs.primaryContainer,
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
              child: SafeArea(
                bottom: false,
                child: Text(
                  'PanDive',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: cs.onPrimaryContainer,
                      ),
                ),
              ),
            ),
            _item(context, HomeSection.tags, Icons.label_outline, t.tags),
            _item(context, HomeSection.equipment, Icons.tune_outlined, t.equipment),
            _item(context, HomeSection.stats, Icons.bar_chart_outlined, t.navStats),
            const Divider(),
            _push(context, Icons.luggage_outlined, t.trips,
                (_) => TripsScreen(db: db, settings: settings)),
            // Web (for now): no files on disk -> no documents. Tools hides
            // its file-based entries there itself. Backup there is only the
            // Drive account + sync.
            if (!isWeb)
              _push(context, Icons.folder_outlined, t.documents,
                  (_) => DocumentsScreen(db: db),
                  alert: _docsAlert()),
            _push(context, Icons.build_outlined, t.tools,
                (_) => ToolsScreen(settings: settings, db: db)),
            _push(context, Icons.cloud_upload_outlined, t.backup,
                (_) => BackupScreen(settings: settings, onReplaceContent: onReplaceContent)),
            _push(context, Icons.settings_outlined, t.settings,
                (_) => SettingsScreen(
                    settings: settings, db: db, onChangeDb: onChangeDb)),
            _push(context, Icons.info_outline, t.about, (_) => const AboutScreen(),
                alert: availableUpdate.value != null),
          ],
        ),
      ),
    );
  }

  bool _docsAlert() {
    final now = DateTime.now();
    return db.listDocuments().any((d) {
      final s = d.status(now);
      return s == DocStatus.expired || s == DocStatus.soon;
    });
  }

  Widget _push(BuildContext context, IconData icon, String label,
      WidgetBuilder builder,
      {bool alert = false}) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: alert
          ? Icon(Icons.circle,
              size: 12, color: Theme.of(context).colorScheme.error)
          : null,
      onTap: () {
        Navigator.pop(context);
        Navigator.of(context).push(MaterialPageRoute(builder: builder));
      },
    );
  }

  Widget _item(
      BuildContext context, HomeSection section, IconData icon, String label) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      selected: selected == section,
      onTap: () {
        Navigator.pop(context);
        onSelected(section);
      },
    );
  }
}
