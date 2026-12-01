/// Build identity baked in at compile time by the Makefile (`--dart-define`):
/// the version (`git describe` without the "v") and the short commit hash.
/// Builds made without the Makefile (plain `flutter run`) report "dev".
library;

const appVersion = String.fromEnvironment('PANDIVE_VERSION', defaultValue: 'dev');
const appCommit = String.fromEnvironment('PANDIVE_COMMIT');

/// In-app updater (checks GitHub releases, downloads and installs the APK).
/// On for the sideloaded APK; off for Google Play builds (`make aab`), where
/// updates come from the store and self-updating isn't allowed.
const updaterEnabled =
    bool.fromEnvironment('PANDIVE_UPDATER', defaultValue: true);
