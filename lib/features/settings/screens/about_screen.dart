/// About / contact: short description, email to report bugs, links to the
/// repository and releases, and the "new version" card when there is one.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:pandive/core/build_info.dart';
import 'package:pandive/core/services/app_update.dart';
import 'package:pandive/features/settings/widgets/update_card.dart';
import 'package:pandive/l10n/app_localizations.dart';

const _email = 'pandive@drslump.org';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  @override
  void initState() {
    super.initState();
    checkForUpdate(force: true); // fresh answer when the user looks
  }

  void _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  Future<void> _contact(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = AppLocalizations.of(context).emailCopied;
    final uri = Uri(
        scheme: 'mailto', path: _email, queryParameters: {'subject': 'PanDive'});
    final ok = await launchUrl(uri);
    if (!ok) {
      await Clipboard.setData(const ClipboardData(text: _email));
      messenger.showSnackBar(SnackBar(content: Text(copied)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t.about)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset('assets/logo/pandive_splash.png',
                  width: 96, height: 96),
            ),
            const SizedBox(height: 12),
            Text('PanDive', style: tt.headlineSmall),
            const SizedBox(height: 4),
            SelectableText(t.aboutVersion(appVersion), style: tt.bodyMedium),
            if (appCommit.isNotEmpty)
              SelectableText(t.aboutCommit(appCommit), style: tt.bodySmall),
            ValueListenableBuilder<AppUpdate?>(
              valueListenable: availableUpdate,
              builder: (_, u, _) => u == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: UpdateCard(update: u)),
            ),
            const SizedBox(height: 16),
            Text(t.aboutIntro, textAlign: TextAlign.center, style: tt.bodyMedium),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.email_outlined),
              label: Text(t.contactEmail),
              onPressed: () => _contact(context),
            ),
            const SizedBox(height: 8),
            SelectableText(_email, style: tt.bodySmall),
            const SizedBox(height: 24),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.code),
              title: Text(t.aboutSourceCode),
              subtitle: const Text(repoUrl),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => _open(repoUrl),
            ),
            // Play builds: no pointer to sideloaded APKs.
            if (updaterEnabled)
              ListTile(
                leading: const Icon(Icons.new_releases_outlined),
                title: Text(t.aboutReleases),
                subtitle: Text(t.aboutReleasesHint),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _open(releasesUrl),
              ),
          ],
        ),
      ),
    );
  }
}
