/// Language and theme (light/dark/automatic) selectors for Settings.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/widgets/section_header.dart';
import 'package:pandive/l10n/app_localizations.dart';

class LanguageThemeSelectors extends StatelessWidget {
  final Settings settings;
  const LanguageThemeSelectors({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final current = settings.locale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(t.language),
        RadioGroup<Locale?>(
          groupValue: current,
          onChanged: settings.setLocale,
          child: Column(children: [
            for (final o in <(Locale?, String)>[
              (null, t.languageSystem),
              (const Locale('es'), t.languageSpanish),
              (const Locale('en'), t.languageEnglish),
              (const Locale('fr'), t.languageFrench),
              (const Locale('ca'), t.languageCatalan),
              (const Locale('eu'), t.languageBasque),
            ])
              RadioListTile<Locale?>(value: o.$1, title: Text(o.$2)),
          ]),
        ),
        const Divider(),
        SectionHeader(t.theme),
        RadioGroup<ThemeMode>(
          groupValue: settings.themeMode,
          onChanged: (v) => v == null ? null : settings.setThemeMode(v),
          child: Column(children: [
            for (final o in <(ThemeMode, String)>[
              (ThemeMode.system, t.themeSystem),
              (ThemeMode.light, t.themeLight),
              (ThemeMode.dark, t.themeDark),
            ])
              RadioListTile<ThemeMode>(value: o.$1, title: Text(o.$2)),
          ]),
        ),
      ],
    );
  }
}
