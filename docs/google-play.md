# Publishing on Google Play

How PanDive is published on Google Play, and the answers to Play Console's
forms. The store listing itself (titles, descriptions, icon, feature graphic,
screenshots) lives in `fastlane/metadata/android/<locale>/`, the layout that
fastlane `supply` and F-Droid understand.

## Build

```
make aab
```

Builds `build/app/outputs/bundle/release/app-release.aab`: every ABI, signed
with the upload key (`android/key.properties`), and **without the in-app
updater** (`UPDATER=0`):

- Dart: `PANDIVE_UPDATER=false`, so there is no GitHub update check, no update
  card or badge, and no link to the releases page in *About*.
- Manifest: the `src/noupdater` overlay removes `REQUEST_INSTALL_PACKAGES` and
  the FileProvider that hands the APK to the installer. Play does not allow
  apps to update themselves outside the store.

The sideloaded APK (`make apk`) keeps the updater. `make apk UPDATER=0` builds
an APK without it.

`versionCode` is the commit count (see the `Makefile`), so every bundle built
from a newer commit can be uploaded.

## App signing (one-time, before the first upload)

Play re-signs the app with the *app signing key*. We give Play **our existing
release key**, so the Play build and the GitHub APK share one signature and
users can move between them without uninstalling (and losing their data).

1. Play Console → the app → *Test and release → App integrity → Play app
   signing* → *Use a different key* → *Export and upload a key from Java
   keystore*.
2. Download `pepk.jar` and `encryption_public_key.pem` from that page and run:

   ```
   java -jar pepk.jar --keystore=android/app/pandive-release.jks \
     --alias=<keyAlias from android/key.properties> \
     --output=pandive-signing.zip --include-cert --rsa-aes-encryption \
     --encryption-key-path=encryption_public_key.pem
   ```

3. Upload `pandive-signing.zip`, then delete it.
4. The same keystore is also the *upload key* (the one `make aab` signs with).
   Keep an offline backup of `pandive-release.jks` and its passwords.

This choice cannot be changed after the first release.

## Google OAuth (Drive)

The OAuth consent screen (Google Cloud → Google Auth Platform → Audience) must
be **In production**: in *Testing*, only listed test users can sign in and
their tokens expire after 7 days. The scopes (`drive.file`, `openid`,
`email`) are non-sensitive, so no verification is needed. Uploading a logo to
the consent screen does trigger *brand verification* (homepage and privacy
policy on a domain verified in Search Console), so we don't set one.

Android sign-in uses AppAuth with the native ("iOS" type) client, which is not
tied to the signing certificate, so Play signing doesn't affect it.

## Store listing

| Field | Where |
|---|---|
| App name (≤ 30) | `fastlane/metadata/android/<locale>/title.txt` |
| Short description (≤ 80) | `.../short_description.txt` |
| Full description (≤ 4000) | `.../full_description.txt` |
| App icon 512×512 | `fastlane/metadata/android/en-US/images/icon.png` |
| Feature graphic 1024×500 | `fastlane/metadata/android/en-US/images/featureGraphic.png` |
| Phone screenshots | `fastlane/metadata/android/<locale>/images/phoneScreenshots/` |

Locales: `en-US` (default), `es-ES`, `ca`, `eu-ES`, `fr-FR`.

Screenshots: PNG or JPEG, 2 to 8 per device type, 9:16 (portrait), each side
between 320 and 3840 px. Use at least 1080 px wide so Play can feature them.

Other listing details:

- **Category**: Sports. **Tags**: diving, logbook.
- **Contact email**: pandive@drslump.org. **Website**:
  https://github.com/javipolo/pandive
- **Privacy policy**: https://javipolo.github.io/pandive/privacy.html
  (source `web/privacy.html`).

Do not put other products' names (DiveMate, Subsurface, Shearwater...) in the
title: Play treats that as impersonation or keyword spam. Mentioning
compatibility in the description is fine.

## App content forms

**Privacy policy**: the URL above.

**Ads**: the app contains no ads.

**App access**: all functionality is available without special access. Note
for reviewers: *"No account needed. Downloading dives requires a Bluetooth
dive computer; everything else works on an empty logbook. Google Drive backup
is optional and uses the reviewer's own Google account."*

**Content rating** (IARC questionnaire): category *Utility, Productivity,
Communication or Other*. Every answer is *No* (no violence, sexual content,
gambling, user-to-user interaction or content sharing, no location sharing
with other users, no digital purchases). Expected result: Everyone / PEGI 3.

**Target audience**: 18 and over. This keeps the app outside the Families
policy. The app isn't aimed at children.

**Data safety**:

- *Does the app collect or share user data?* Yes, collects (the optional Drive
  backup sends data off the device).
- *Is all data encrypted in transit?* Yes (HTTPS only).
- *Can users request that data be deleted?* Yes: the data lives on the device
  and in the user's own Drive; disconnecting Drive and deleting PanDive's
  files there removes it. There is no account to delete.
- Data types, all **collected, not shared, optional, purpose: App
  functionality**, none processed ephemerally:
  - *Personal info → Email address*: shows which Google account is
    connected.
  - *App activity → Other user-generated content*: the logbook, backed up to
    the user's own Google Drive.
- Not collected: location ("my location" on the map is used on the device
  only and never stored or sent), contacts, photos, files outside the app,
  identifiers, diagnostics, analytics.

**Other declarations**: not a news, government, financial, health or COVID-19
app. No background-location declaration is needed (location is foreground
only) and exact alarms aren't used (expiry reminders are inexact).

**Foreground service permissions**: the bundle carries
`FOREGROUND_SERVICE_SHORT_SERVICE`, added by WorkManager (`workmanager`
plugin), which runs the automatic Google Drive backup and sync. If Play
Console asks for a declaration, the task is *"finish uploading the logbook
backup to the user's own Google Drive after a change; it takes a few seconds
and must finish even if the user leaves the app"*. Geolocator declares a
location service, but without `FOREGROUND_SERVICE_LOCATION`, so it needs no
declaration.

To check what a bundle requests:

```
unzip -p build/app/outputs/bundle/release/app-release.aab \
  base/manifest/AndroidManifest.xml | strings | grep -o 'android.permission\.[A-Z_]*' | sort -u
```

## Release tracks

New personal developer accounts must run a **closed test with at least 12
testers opted in for 14 consecutive days** before they can apply for
production. Testers join through the opt-in link and install from Play; daily
use isn't required, but the production application asks how testing went,
so collect their feedback. If fewer than 12 stay opted in, the 14 days start
over.

1. Internal testing: upload the first bundle, check BLE download and Drive
   sign-in on a Play-installed build.
2. Closed testing: 12+ testers, 14 days.
3. Apply for production; first review takes a few days.
