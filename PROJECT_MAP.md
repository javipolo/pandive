# PROJECT_MAP — index of `lib/`

Read this BEFORE searching with Grep/Glob: it takes you straight to the right `.dart`.
Keep it up to date when creating/moving/deleting files in `lib/`.

Feature-first structure: `core/` (cross-cutting) + `features/<name>/` (each
with `screens/` and, if needed, `widgets/`).

## Core / Config

- `lib/main.dart` -> startup: init locale, load settings, launch the app
- `lib/app.dart` -> MaterialApp, global text scale
- `lib/core/build_info.dart` -> appVersion / appCommit baked in by the Makefile (--dart-define) for the About screen
- `lib/features/home/screens/app_root.dart` -> AppRoot: picks the screen; creates an empty DB on first launch, or the load screen (Change DB / error; on web when there's no stored logbook)
- `lib/core/text/locale_resolution.dart` -> resolveAppLocale: English runs as en_GB (day/month/year, 24 h, also in the system date/time pickers)
- `lib/core/pdf_theme.dart` -> pdfTheme(): Roboto for every exported PDF (the built-in fonts lack letters)
- `lib/core/platform.dart` -> web-safe platform checks (isWeb/isAndroid/isLinux); use instead of dart:io Platform
- `lib/core/text/relative_date.dart` -> "human" date: "Today 17:12" / "Yesterday 21:23" / full date (backup list)
- `lib/core/text/date_formats.dart` -> dayFormat / dayTimeFormat: the app's date formats
- `lib/core/services/app_update.dart` -> update check: GitHub latest release vs appVersion (isNewerVersion, availableUpdate, checkForUpdate once per run); repoUrl/releasesUrl
- `lib/core/services/apk_update_install.dart` -> downloads the release APK to cache/updates and opens the installer (channel pandive/update, UpdateInstaller.kt)
- `lib/core/services/home_navigation.dart` -> HomeSection + section requests to HomeScreen (requestDivesList) + showImportedDives: how every import ends (refresh, pop to root, dive list)
- `lib/core/services/share_file.dart` -> shareOrSaveFile: share (mobile) or "Save as…" (Linux) a generated file + appMessengerKey (snackbars without context)
- `lib/features/home/logic/opened_file.dart` -> incoming file (open with / share; .ddb, SSI CSV, sites JSON, .ssrf): consume + stream
- `lib/core/services/data_revision.dart` -> global signal for soft tab refresh (without reopening the DB)
- `lib/core/theme/app_theme.dart` -> Material 3 theme (dive blue)
- `lib/core/settings/settings.dart` -> preferences: text scale, DB path, language, theme, night hours, merge gap, dive computer debug log
- `lib/l10n/app_<code>.arb` -> translations (EN template + ES/CA/EU/FR); `AppLocalizations` is generated with `flutter gen-l10n`
- `lib/core/services/dive_computer.dart` -> libdivecomputer bridge: models, BLE scan, permissions
- `lib/core/services/drive/drive_backup.dart` -> DriveBackupService: the Drive client and its folder; operations in the parts, sign-in in drive_auth
- `lib/core/services/drive/auth/drive_auth.dart` -> DriveAuth: interface of the Google session; DriveSignInCancelled
- `lib/core/services/drive/auth/platform_drive_auth.dart` -> platformDriveAuth: which DriveAuth each platform uses
- `lib/core/services/drive/auth/stored_drive_auth.dart` -> StoredDriveAuth: session kept between runs (refresh token in secure storage; Android, Linux)
- `lib/core/services/drive/auth/oauth_tokens.dart` -> OAuthTokens, OAuthGrants (who gets them: AppAuthGrants, DesktopOAuth), GrantRefused
- `lib/core/services/drive/auth/app_auth_grants.dart` -> AppAuthGrants: Google OAuth on Android (flutter_appauth)
- `lib/core/services/drive/auth/web_drive_auth.dart` -> WebDriveAuth: session on web, ~1 h token in memory + remembered email as login hint
- `lib/core/services/drive/auth/web_oauth.dart` -> conditional export: browser Google OAuth (initWebOAuth/requestWebToken)
- `lib/core/services/drive/auth/web_oauth_web.dart` -> Google Identity Services token client (popup)
- `lib/core/services/drive/auth/web_oauth_stub.dart` -> native stub of web_oauth
- `lib/core/services/drive/unload_guard.dart` -> conditional export: installUnloadGuard (web: ask before closing with unsynced changes)
- `lib/core/services/drive/unload_guard_web.dart` -> beforeunload listener
- `lib/core/services/drive/unload_guard_stub.dart` -> native no-op
- `lib/core/services/drive/auth/desktop_oauth.dart` -> DesktopOAuth (OAuthGrants): Google OAuth on Linux, loopback + PKCE in the system browser
- `lib/core/services/drive/drive_backup_ops.dart` -> operations: backupNow/backupIfNeeded/backupIfChanged/list/downloadBackup/pruning
- `lib/core/services/drive/drive_sync_ops.dart` -> Drive for sync: sync-logbook.ddb.gz file (gzip, md5), discarded version as backup, documents zip if changed, per-device presence
- `lib/core/services/drive/network.dart` -> onUnmeteredNetwork (WiFi/ethernet vs mobile data) for the "WiFi only" options; isOfflineError
- `lib/core/services/drive/sync_logic.dart` -> pure sync decision (none/upload/download/diverged) from remote md5 + local stamp vs base
- `lib/features/dives/logic/export/image_clipboard.dart` -> copy PNG to the clipboard (Linux: native channel `pandive/clipboard`, GTK)
- `lib/core/services/drive/sync_controller.dart` -> global SyncController (syncController) + SyncHost (what AppRoot gives it): state, triggers (open/resume, after editing, ~2 min, exit), upload/download/resolve divergence
- `lib/core/services/drive/sync_upload.dart` -> sync upload shared by the controller and the worker: observeSync, uploadSnapshot, forgetSyncBase/detachSync (another logbook was opened), saveBaseCopy, syncUploadInBackground
- `lib/core/services/drive/snapshot.dart` -> snapshotBytes: consistent copy of an open logbook + its last-write stamp
- `lib/core/services/drive/drive_error_text.dart` -> driveErrorText: user text for an exception of a Drive operation (signed out / offline / not a logbook / other)
- `lib/core/services/drive/backup_worker.dart` -> WorkManager: periodic background backup (~12h, WiFi) if the DB changed + fallback sync upload on exit (enqueueSyncUpload)
- `lib/core/services/drive/backup_util.dart` -> pure helpers: names (PanDive-….ddb.gz), prune to 10, restoreWouldLoseData
- `lib/core/storage/logbook_path.dart` -> newDbPath: where another logbook goes (new file; on web always the same one)
- `lib/core/storage/documents_storage.dart` -> documents/ folder on disk (save/delete/path); used by UI and backup
- `lib/core/services/doc_notifications.dart` -> local expiry notifications (30/7/1/0 days); permission only if there are docs with expiry; payload=docId, tapping opens the document (tappedDocId / consumeNotificationLaunch)

### Core · database (one library with `part`s)
- `lib/core/db/divemate_db.dart` -> opens .ddb, owner, helpers; declares the parts
- `lib/core/db/open/sqlite_open.dart` -> conditional export of the SQLite backend: initSqlite/openSqlite + DB file helpers (dbFileExists/readDbFile/writeDbFile/deleteDbFile/tempDbPath: disk or IndexedDB)
- `lib/core/db/open/sqlite_open_io.dart` -> native backend (FFI, file on disk)
- `lib/core/db/open/sqlite_open_web.dart` -> web backend (WASM sqlite3.wasm + IndexedDB file system, survives reloads)
- `lib/core/db/dives/db_queries.dart` -> reads: list/get dives, previousDive/nextDive, cylinders, next number
- `lib/core/db/dives/db_profile.dart` -> profile decode (depth/temperature/deco), `sampleExtra`/`storeSampleExtra` (PandiveSampleExtra: ppo2/cns/pressure/rbt per sample) and the figures derived from it
- `lib/core/db/dives/db_stats.dart` -> aggregate stats + personalRecords
- `lib/core/db/dives/db_writes.dart` -> writes: edit and create dives
- `lib/core/db/dives/db_dive_draft.dart` -> createDive / updateDiveFromDraft (DiveDraft): writes only what changed
- `lib/core/db/transfer/db_import.dart` -> import downloaded dives (dedupe, Profile4 deco, gas)
- `lib/core/db/schema/db_encode.dart` -> encode profiles to DiveMate format (Profile/Profile2/Profile4); _decoFlag (Logbook.Deco)
- `lib/core/db/transfer/db_fingerprints.dart` -> where the download from each dive computer got to (fingerprints) + rewindDownloadsTo (debug)
- `lib/core/db/transfer/db_copy.dart` -> copyDiveFrom: the one way to copy a dive between .ddb files (all data, site, port, buddies, cylinders, tags, optional profile with gas and sensors); copyPort
- `lib/core/db/chunked_writes.dart` -> writeInChunks: long batches of writes, one transaction per chunk, yielding and reporting progress
- `lib/core/db/schema/db_schema.dart` -> Pandive's own tables and columns (add new ones here); _hasTable/_hasColumn checks for read-only files that lack them
- `lib/core/db/schema/db_create.dart` -> create a new empty .ddb (DiveMate schema + diver)
- `lib/core/db/schema/db_helpers.dart` -> library helpers (parse, uuid, timestamp, row mapping) + _live()/_ofOwner(): the owner's-dives filter every query uses
- `lib/core/db/lists/db_buddies.dart` -> buddies (Buddy): list, create/rename/delete, dives per buddy, backfillBuddyIds (links old Buddy text)
- `lib/core/db/lists/db_buddies_merge.dart` -> mergeBuddies: merges several buddies into one (reassigns BuddyIDs, deletes the rest)
- `lib/core/db/lists/db_trips.dart` -> trips: create/rename/delete, assign dives (PandiveTripId), trip buddies
- `lib/core/db/lists/db_ports.dart` -> ports (PandivePort: name + GPS): CRUD with usage count, findOrCreatePort, trip departure/arrival (PandiveTrip.DeparturePortId/ArrivalPortId; same port = arrival equals departure), per-dive port (Logbook.PandivePortId), portsForDives
- `lib/core/db/lists/db_sites.dart` -> sites (Place): list/get/create/update, find-or-create (Lat/Lon stored in the logbook's coordinate style)
- `lib/core/db/lists/db_coords.dart` -> coordinate style of the sites: coordStyleCounts, coordStyle (majority; decimal when none), convertCoordinates (DMS ↔ decimal)
- `lib/core/db/dives/db_tanks.dart` -> cylinders per dive, "my cylinders" presets, purge of blank cylinders (purgeBlankTanks)
- `lib/core/db/dives/db_gear.dart` -> weight/suit/undersuit: gearToRepeat (last dive of the type, else any; within a year), repeated on download, PandiveGearAuto mark, setDivesGear (batch), used suits
- `lib/core/db/dives/db_bulk.dart` -> batch edits on a selection: setDivesType, addTagToDives/removeTagFromDives (own link), ownTagCounts (caller wraps in inTransaction)
- `lib/core/db/dives/db_merge.dart` -> merge dives (concatenated profile, union of data)
- `lib/core/db/lists/db_dive_types.dart` -> dive types + cylinder template + tags (PandiveDiveTypeTag) + notes
- `lib/core/db/transfer/db_computers.dart` -> saved dive computers (by MAC)
- `lib/core/db/schema/db_meta.dart` -> UTC last-write stamp (PandiveMeta + per-table triggers); lastWriteUtc / lastWriteUtcOf(path); key/value in PandiveMeta
- `lib/core/db/dives/db_numbering.dart` -> automatic numbering (consecutive, chronological, from a first number; config in PandiveMeta): renumberPlan/renumberDives/autoRenumber, isOutOfOrder, numberForNewDive
- `lib/core/db/dives/db_surfint.dart` -> surface interval on dive computer download: linkSurfint (fills the new dive's Surfint from the previous logbook dive and recounts the next one if it was counted from that same dive); called by importDownloaded. File imports pass the file's own value to importExternalDive (surfaceInterval)
- `lib/core/db/lists/db_documents.dart` -> documents (PandiveDocument): metadata CRUD (image on disk)
- `lib/core/gas_consumption.dart` -> computeRmv (l/min) and computeSac (bar/min) from cylinder pressures
- `lib/core/surface_interval.dart` -> surface interval basics: parseSurfint / formatSurfint ("H:MM") and gapMinutes (end of previous dive -> start)
- `lib/core/wall_clock.dart` -> date arithmetic without time zones (clockDifference, moveClock, calendarDays): summer time doesn't shift dives or expiries
- `lib/core/export/subsurface_export.dart` -> generates the Subsurface XML (.ssrf)
- `lib/core/export/ddb_export.dart` -> builds shared .ddb files: buildTempDdb, copyDives (chunked), fileNameSafe; used by trip and selection export
- `lib/core/import/subsurface_import.dart` -> imports the Subsurface XML (.xml/.ssrf) into the logbook; hands UDDF documents to uddf_import
- `lib/core/import/uddf_import.dart` -> imports UDDF 3.x (Subsurface, Shearwater, Suunto…): sites, buddies, mixes/tanks, computer, profile; SI units (K, Pa, m³)
- `lib/core/import/xml_dive_chunks.dart` -> XmlDiveFile: a big XML's dives in batches read in an isolate: review (rows for the list) and importInto (all or the ticked ones); xmlElementRanges/xmlSection
- `lib/core/import/dive_import_row.dart` -> DiveImportRow: a dive of a file in the import review list
- `lib/core/import/ssi_csv_import.dart` -> imports the SSI logbook CSV (columns by position; tags; dedupe by day+depth+duration+time with the closest candidate; can fill matched dives instead of adding them)
- `lib/core/import/ssi_csv_fields.dart` -> SSI CSV cell parsing: CSV, multi-language dates, duration, depth, glued buddies + center + computer
- `lib/core/widgets/dialogs/import_progress.dart` -> withProgressBar: progress-bar dialog for long tasks (optional text format)
- `lib/core/widgets/review_list_scaffold.dart` -> ReviewListScaffold: header + rows to tick + select all + action (n); the import and fill review screens
- `lib/core/widgets/report_errors.dart` -> reportErrors / reportSaveErrors: run a task, show a snackbar if it fails and return whether it went well
- `lib/core/widgets/run_logbook_tool.dart` -> runLogbookTool: ending of tools and batch actions ("working" notice, refresh, rows changed or the error)
- `lib/core/widgets/dialogs/choice_sheet.dart` -> showChoiceSheet: generic bottom-sheet list of options
- `lib/core/db/transfer/db_import_ext.dart` -> inserts an external dive (profile, cylinders, site, buddies, tags); fillDiveFromImport (fills only what an existing dive lacks)
- `lib/core/text/decimal.dart` -> parseDecimal: number typed by the user (comma or point)
- `lib/core/text/collate.dart` -> accent-insensitive alphabetical comparison
- `lib/core/geo/coords.dart` -> coordinates: parseCoord/parseLat/parseLon (decimal, DiveMate DMS, deg+min; range-checked) and formatCoord (CoordStyle decimal/dms)

### Core · models (`models.dart` is the barrel)
- `lib/core/models/models.dart` -> barrel: re-exports all models
- `lib/core/models/dive.dart` -> dive (Logbook row)
- `lib/core/models/dive_draft.dart` -> DiveDraft: the editable part of a dive, as the editor handles it
- `lib/core/models/external_dive.dart` -> ExternalDive: a dive read from another program's file, before importing it
- `lib/core/models/dive_profile.dart` -> sampled profile (times/depths/temps)
- `lib/core/models/cylinder.dart` -> cylinder/mix (+ gas label)
- `lib/core/models/dive_site.dart` -> dive site with dive count
- `lib/core/models/site_draft.dart` -> SiteDraft: the editable part of a site
- `lib/core/models/buddy.dart` -> buddy (name, dive count, last dive)
- `lib/core/models/tank_preset.dart` -> reusable cylinder type (name, litres, material)
- `lib/core/models/dive_computer_ref.dart` -> saved dive computer (MAC+name+model)
- `lib/core/models/dive_type.dart` -> dive type (name + cylinder template + inherited tags + notes)
- `lib/core/models/dive_gear.dart` -> DiveGear: weight + suit + undersuit, repeated from dive to dive
- `lib/core/models/tag.dart` -> tag + InheritedTag/TagSource (tag a dive gets from its site or dive type)
- `lib/core/models/document.dart` -> diver document (image + expiry); DiveDoc + DocStatus
- `lib/core/models/downloaded_dive.dart` -> dive downloaded from the computer (+ samples/gases, JSON parse)
- `lib/core/models/logbook_stats.dart` -> aggregate stats
- `lib/core/models/personal_records.dart` -> personal records (deepest/longest/coldest dive)
- `lib/core/models/port.dart` -> port (name, optional lat/lon, usage count)
- `lib/core/models/trip.dart` -> trip (name, dive/buddy count, date range)

### Core · shared widgets
- `lib/core/widgets/save_action.dart` -> AppBar Save button
- `lib/core/widgets/labeled_field.dart` -> text field with label/border
- `lib/features/dives/widgets/editor/star_rating.dart` -> star rating selector
- `lib/features/dives/widgets/editor/date_time_field.dart` -> date+time picker (ListTile)
- `lib/core/widgets/selection_bar.dart` -> action bar in selection (batch) mode
- `lib/features/tools/widgets/option_dialog.dart` -> confirmation dialog with an optional checkbox
- `lib/core/widgets/multi_select.dart` -> MultiSelect mixin: selection mode of a list (start/toggle/all/clear)
- `lib/core/widgets/rename_delete_menu.dart` -> "⋮" row menu with rename and delete
- `lib/core/widgets/dialogs/confirm_dialog.dart` -> confirmation dialog; confirmDelete (one item, by name)
- `lib/core/widgets/dialogs/dialog_actions.dart` -> Cancel + go-ahead buttons of the dialogs that ask for something
- `lib/core/widgets/centered_message.dart` -> icon + text + actions filling the screen
- `lib/core/widgets/dialogs/name_dialog.dart` -> reusable single-field dialogs (name, whole number)
- `lib/core/widgets/section_header.dart` -> title of a group of rows (tools, settings)
- `lib/core/widgets/export_profiles_tile.dart` -> "also export the profiles" checkbox of the export dialogs
- `lib/core/widgets/scroll_helpers.dart` -> scrollToHighlight: scrolls the list to the newly added item
- `lib/core/widgets/dialogs/progress_dialog.dart` -> modal progress dialog (withProgress) for long export/import
- `lib/core/widgets/dialogs/export_file.dart` -> exportFile: how every export ends (progress, share or save, failures told)
- `lib/core/widgets/site_map.dart` -> reusable map (Esri satellite tiles + attribution)
- `lib/core/widgets/suggest_field.dart` -> SuggestField: text field that also offers earlier values in a sheet
- `lib/core/services/map_snapshot.dart` -> siteMapPng: still map image around a point (Esri tiles + pin), null offline; used by the dive PDF
- `lib/core/widgets/dive_detail_fields.dart` -> label/value cell, 2/3-column rows, section separator
- `lib/core/widgets/map/map_picker_screen.dart` -> pick a location on the map (tap + my GPS + search)

## Features

### home
- `lib/features/home/screens/home_screen.dart` -> shell with tabs and menu
- `lib/features/home/widgets/home_nav_bar.dart` -> bottom bar (Dives/Sites/Buddies)
- `lib/features/home/widgets/home_app_bar.dart` -> AppBar: title/search + actions (sync, search, map/sort, collapse)
- `lib/features/home/widgets/search_results_bar.dart` -> result count of the current tab under the search bar
- `lib/features/home/widgets/home_tabs.dart` -> tabs (IndexedStack); listens to data_revision for soft refresh
- `lib/features/home/widgets/home_drawer.dart` -> side menu (Tags/Equipment/Stats + Trips/Documents/Tools/Backup/Settings; no Documents on web)

### load_db
- `lib/features/load_db/screens/load_db_screen.dart` -> pick/create a .ddb or import .ssrf (with enum DbLoadError)
- `lib/features/load_db/widgets/load_db_buttons.dart` -> buttons: restore from Google Drive (card) / open .ddb / create new / import Subsurface
- `lib/features/load_db/widgets/drive_restore_card.dart` -> "Already using PanDive?" card: explains PanDive fetches the logbook from Drive + button
- `lib/features/load_db/logic/open_from_drive.dart` -> openFromDrive: sign in, download the newest of sync logbook / latest backup (sync file -> sync base, sync on)
- `lib/features/load_db/logic/load_db_files.dart` -> pick .ddb (own copy: documents dir, or IndexedDB on web), pick text file

### tags
- `lib/features/tags/screens/tags_tab.dart` -> tag list (create/rename/delete, view dives)
- `lib/core/db/lists/db_tags.dart` -> tags: per-dive link + per-site link (PandiveSiteTag) + per-dive-type link (PandiveDiveTypeTag, matched by Logbook.Divetype name); effective tags = own ∪ site ∪ type (effectiveTagsForDive); inheritedTags(placeId, diveType) with source; diveIdsWithTag/listDivesByTag include inherited
- `lib/features/tags/screens/tag_picker_screen.dart` -> tag multi-select
- `lib/features/tags/widgets/tags_picker_field.dart` -> chosen tags field (chips; inherited site/type tags shown tinted, read-only)
- `lib/features/tags/widgets/tag_chips.dart` -> TagChips: manual tags plain + inherited (site/dive type) tinted with source icon; detail and editor

### sync (between devices)
- `lib/features/sync/widgets/sync_indicator.dart` -> status icon in the top bar
- `lib/features/sync/widgets/sync_sheet.dart` -> sheet: status (syncStatusText), other device open, sync/update/choose version
- `lib/features/sync/widgets/web_storage_notice.dart` -> small strip on top of the web app: Reconnect to Drive (sync on, token missing/expired) or dismissible "only in this browser" notice (sync off), or a warning if the browser offers no storage

### backup (Drive backup)
- `lib/features/backup/screens/backup_screen.dart` -> connect account, manual backup, daily auto backup, sync between devices, restore
- `lib/features/backup/widgets/restore_list.dart` -> list of Drive backups to restore; warns if the local DB is newer than the backup

### settings
- `lib/features/settings/screens/settings_screen.dart` -> settings: language, theme, text size, numbering, merge gap, night, DB, dive computer debug log
- `lib/features/settings/screens/about_screen.dart` -> about / contact: description + report email (mailto, from drawer), links to repo and releases, update card
- `lib/features/settings/widgets/update_card.dart` -> "new version" card: download+install the APK (Android) or open the release page
- `lib/features/settings/widgets/text_scale_control.dart` -> text size control (slider + −/+)
- `lib/features/settings/widgets/language_theme_selectors.dart` -> language and theme radios
- `lib/features/settings/widgets/merge_gap_control.dart` -> merge gap control (slider + visible value)
- `lib/features/settings/widgets/debug_log_control.dart` -> dive computer debug log: on/off + send the saved file (Android)
- `lib/features/settings/widgets/numbering_control.dart` -> numbering settings: automatic on/off + first number (renumbers)
- `lib/features/settings/widgets/repeat_gear_control.dart` -> switch: new dives repeat weight and suits (stored in the logbook)
- `lib/features/settings/widgets/night_hours_control.dart` -> night dive time window (from/to)

### import (files into the logbook)
- `lib/features/import/screens/fill_from_ddb_screen.dart` -> fills own dives by matching against a buddy's .ddb (site + a chosen buddy)
- `lib/features/import/widgets/fill_dive_checklist.dart` -> grouped list of our dives with the matching one, to tick
- `lib/features/import/logic/import_dives.dart` -> planDdbImport (rows, duplicate by date/time) + importDivesFromDb: copies the chosen dives of another .ddb, with summary (DdbImportResult)
- `lib/features/import/logic/review_ddb_import.dart` -> reviewDdbImport: list, import with progress and summary dialog
- `lib/features/import/logic/import_from_file.dart` -> imports from a path, reporting errors (SSI CSV / sites JSON / Subsurface-UDDF XML), pickAndImport, detectIncomingKind (by content) + openIncomingFile: routes a shared/opened file
- `lib/features/import/logic/ddb_fill.dart` -> "fill from a buddy's .ddb": pairs dives by date/time, copies the site and adds a buddy
- `lib/features/import/screens/preview_ddb_screen.dart` -> previews a .ddb read-only; "Import options" FAB with menu (fill / import dives / replace DB)
- `lib/features/import/screens/import_dives_screen.dart` -> pick the dives of a file (.ddb, Subsurface, UDDF) to import (green new / amber already exists, skipped)
- `lib/features/import/screens/import_ssi_screen.dart` -> review the SSI CSV before importing (green new / amber seems to exist, tickable; "fill in existing" switch completes the matched dives), imports with a bar and goes back to the dive list
- `lib/features/import/widgets/import_dive_tile.dart` -> checkbox row for the import lists (ddb and SSI)

### tools
- `lib/features/tools/screens/tools_screen.dart` -> tools: renumber dives, fill surface intervals, import hashtags, export DDB/Subsurface, import SSI CSV, Cleanup section, trash, debug sync (from drawer; on web only the logbook-only tools, no import/export, fill from .ddb or debug)
- `lib/features/tools/logic/surfint_fill.dart` -> "Fill surface intervals" tool: plan dives without Surfint (gap from the previous dive; approx when a time looks like a placeholder: 00:00 or SSI 12:0x) + apply in chunks as "H:MM"
- `lib/features/tools/logic/cleanup_tools.dart` -> "Cleanup" tools (unused buddies/sites, orphan and blank cylinders): confirm, purge, report count
- `lib/features/tools/logic/renumber_tool.dart` -> "Renumber dives" tool: preview of changes + confirmation
- `lib/features/tools/logic/coords_tool.dart` -> "Coordinate format" tool: counts per style, convert all sites to decimal or DiveMate DMS
- `lib/features/tools/logic/link_buddies_tool.dart` -> tool: fills BuddyIDs of old dives (Buddy text without IDs) so they count
- `lib/features/tools/screens/fill_surfint_screen.dart` -> review list for "Fill surface intervals" (dive + new value, untick to skip; approx in amber, unticked) + openFillSurfint
- `lib/features/tools/screens/trash_screen.dart` -> trash: lists deleted dives (Status=2) and restores them (undelete)
- `lib/features/tools/screens/debug_downloads_screen.dart` -> debug: make a dive the last one downloaded and delete the later ones
- `lib/features/tools/logic/export_logbook.dart` -> export the logbook to DiveMate (.ddb)/Subsurface (.ssrf) and all sites (JSON), with progress and error notice

### buddies
- `lib/features/buddies/screens/buddies_tab.dart` -> buddy list (add/rename/delete/batch merge); in-tab sort (name/dives/recent) + toggle for collapsed ">2 years" section at the end
- `lib/features/buddies/widgets/buddy_tile.dart` -> buddy row (avatar, dive count, menu, opens their dives)
- `lib/features/buddies/widgets/buddy_sort_menu.dart` -> menu with the orders of the buddy list
- `lib/features/buddies/logic/merge_buddies_action.dart` -> dialog to pick which one to keep + merge
- `lib/features/buddies/logic/buddy_sort.dart` -> enum BuddySort {name,dives,recent} + sortBuddiesBy
- `lib/features/buddies/screens/buddy_picker_screen.dart` -> buddy multi-select (for editing a dive): search, dive count, sort (alphabetical/dives/recent)

### dives
- `lib/features/dives/screens/dives_tab.dart` -> list + search + "New" + batch selection (delete/merge)
- `lib/features/dives/screens/dive_detail_screen.dart` -> detail: data, profile, cylinders, edit
- `lib/features/dives/screens/filtered_dives_screen.dart` -> filtered list (site/buddy/tag) with batch actions + inner search
- `lib/features/dives/screens/dive_editor_screen.dart` -> dive editor: new (manual entry) or existing; saves a DiveDraft
- `lib/features/dives/screens/profile_fullscreen_screen.dart` -> full-screen profile (landscape)
- `lib/features/dives/widgets/detail/cylinder_tile.dart` -> cylinder card in the detail
- `lib/features/dives/widgets/list/month_grouped_dives.dart` -> dive list by year and month (collapsible, selectable)
- `lib/features/dives/widgets/list/dive_group_header.dart` -> group header (year/month) collapsible/selectable
- `lib/features/dives/widgets/list/dive_row.dart` -> DiveMate-style dive row (big number + 2 lines)
- `lib/features/dives/widgets/list/add_dive_sheet.dart` -> "add" sheet: manual entry or transfer
- `lib/features/dives/widgets/list/dives_selection_bar.dart` -> selection bar: icons (select all/stats) + overflow menu (dive type/weight and suit/add tag/remove tag/adjust time/trip/merge/export/delete)
- `lib/features/dives/logic/bulk_edit.dart` -> batch actions on the selection: set/clear dive type (+ type cylinders like the editor), add tag (existing/new), remove own tag (reports those still inheriting it)
- `lib/features/dives/logic/gear_edit.dart` -> weight and suit in batch (runBulkGear) + reviewRepeatedGear: what a download repeated, with "Change"
- `lib/features/dives/logic/adjust_time.dart` -> batch time adjustment: new time of the first dive, same offset to all
- `lib/features/dives/widgets/detail/gas_segments.dart` -> gas switches (color/label) for the enlarged chart
- `lib/features/dives/widgets/list/dives_action_list.dart` -> dive list with batch selection + actions (stats/merge/time/export/trip/dive type/tags/delete); used by the tab and filtered lists
- `lib/features/dives/logic/export/export_selection.dart` -> exports the selected dives to a full .ddb (optional profiles) and shares it; works for "Import dives" and "Fill"
- `lib/features/dives/widgets/list/export_selection_dialog.dart` -> dialog: logbook name + "also export profiles" checkbox
- `lib/features/dives/widgets/detail/dive_detail_body.dart` -> detail body by sections (number/date, site, buddy + dive type + tags, profile + surface interval + metrics, gases, deco, cylinders)
- `lib/features/dives/widgets/detail/profile_section.dart` -> profile section: compact chart + share / full-screen buttons
- `lib/features/dives/logic/export/share_profile.dart` -> PNG image of the profile (ProfileShareCard: title, chart and footer with duration/min temp/depths/deco; same on all platforms): share (mobile) or copy to clipboard (Linux)
- `lib/features/dives/logic/dive_groups.dart` -> groupByYearMonth: years and months of a dive list, for the collapsible headers
- `lib/features/dives/logic/dive_facts.dart` -> DiveFacts: duration, max/avg depth, min temp, deco (TTS/max ceiling, time with ceiling) from the record + profile; used by the detail and the exported image
- `lib/features/dives/logic/dive_metrics.dart` -> DiveMetrics: DiveFacts + avg temp, SAC/RMV, max ppO2/ppHe; used by the detail and the PDF
- `lib/features/dives/logic/export/export_dive.dart` -> exportDive: "Export dive" button of the detail, picks PDF / PDF with data table / CSV, then the sample period; writes the CSV
- `lib/features/dives/logic/export/profile_table.dart` -> ProfileTable: every profile sample in columns (only those with data), and its CSV; `every(step)` thins it (keeps the last row, carries sparse readings); used by the PDF table and the CSV
- `lib/features/dives/logic/export/sample_period.dart` -> periods offered to thin the exported samples (whole multiples of the interval), their labels and row counts
- `lib/features/dives/logic/export/dive_file_name.dart` -> diveFileName: "pandive_<date>_<site>.<ext>"
- `lib/features/dives/logic/export/export_dive_pdf.dart` -> exportDivePdf: downloads the map, builds the PDF of a dive and shares/saves it
- `lib/features/dives/logic/export/dive_pdf.dart` -> buildDivePdf: PDF document of a dive (data, profile, cylinders, location with map, notes, optional samples table)
- `lib/features/dives/logic/export/dive_pdf_chart.dart` -> pdfProfileChart: profile chart drawn as PDF vectors (same scales as ProfileChart)
- `lib/features/dives/logic/export/dive_pdf_parts.dart` -> PDF pieces: headings, label/value grid, key figures, cylinder table, profile samples table
- `lib/features/dives/logic/surface_interval.dart` -> surface interval for the UI: stored Surfint or computed from the previous dive; readable format
- `lib/features/dives/logic/apply_dive_type.dart` -> apply type: drops empty cylinders (no pressures) and adds the type's not already filled (same size+material)
- `lib/features/dives/logic/offer_renumber.dart` -> after create/edit without automatic numbering: offers to renumber if the dive is out of order
- `lib/features/dives/logic/dive_search.dart` -> accent-insensitive dive search filter (foldContains)
- `lib/features/dives/widgets/editor/dive_form.dart` -> editable scalar fields (+ controllers)
- `lib/features/dives/widgets/editor/gear_dialog.dart` -> dialog for weight, suit and undersuit of one or more dives
- `lib/features/dives/widgets/editor/site_picker_field.dart` -> chosen site field
- `lib/features/dives/widgets/editor/buddies_picker_field.dart` -> chosen buddies field (chips)
- `lib/features/dives/widgets/editor/tanks_editor.dart` -> cylinder editor + SAC
- `lib/features/dives/widgets/detail/profile_chart.dart` -> profile chart (depth + temp on right axis, touch line)
- `lib/features/dives/widgets/detail/profile_chart_axes.dart` -> profile chart axes and tooltip

### plan (gas planner)
- `lib/features/plan/screens/plan_dive_screen.dart` -> interactive planner: preloads averages, recalculates live
- `lib/features/plan/widgets/plan_inputs.dart` -> fields (dive type, RMV, depth, time, volume, start pressure, reserve)
- `lib/features/plan/widgets/plan_results.dart` -> results (gas, colored end pressure per cylinder, margin, max time)
- `lib/features/plan/widgets/plan_reserve_field.dart` -> reserve selector (35/50 bar, thirds 1/3, quarters 1/2, custom)
- `lib/features/plan/widgets/plan_cylinders_field.dart` -> editable cylinder list (litres + reserve/empties flag); PlanCyl
- `lib/features/plan/logic/gas_plan.dart` -> gas planning: gas needed, end pressure, max time (pure logic)

### ports
- `lib/features/ports/screens/port_picker_screen.dart` -> port list: pick, new (picked straight away), edit, delete (unlinks); usage count
- `lib/features/ports/screens/port_edit_screen.dart` -> create/edit port: name + lat/lon + pick on map
- `lib/features/ports/widgets/port_picker_field.dart` -> chosen-port field (boat icon, clear) + pickPort; used by the dive editor and trip detail
- `lib/features/ports/widgets/port_marker.dart` -> portMarker: boat-in-blue-circle map marker, tap shows name + role

### documents
- `lib/features/documents/screens/documents_screen.dart` -> list with expiry status + add + multi-export to PDF
- `lib/features/documents/screens/document_detail_screen.dart` -> view large image, edit, delete, share (PDF)
- `lib/features/documents/screens/document_edit_screen.dart` -> add/edit metadata (title/notes/expiry)
- `lib/features/documents/screens/crop_screen.dart` -> custom crop (crop_your_image): rotate 90°, free rectangle, confirm
- `lib/features/documents/logic/document_import.dart` -> pick source (camera/gallery/PDF), render PDF, crop, save
- `lib/features/documents/logic/document_export.dart` -> generates a PDF with the selected ones and shares it
- `lib/features/documents/widgets/document_tile.dart` -> row (thumbnail + title + status)
- `lib/features/documents/widgets/document_status.dart` -> color/label per expiry status
- `lib/features/documents/widgets/documents_banner.dart` -> summary notice (expired/expiring soon)

### trips
- `lib/features/trips/screens/trips_screen.dart` -> trip list (create/rename/delete)
- `lib/features/trips/screens/trip_detail_screen.dart` -> detail: view dives, stats (SelectionStatsScreen over the trip dives), map (sites numbered + ports as boats, route departure → sites → arrival), ports, buddies (edit/from dives)
- `lib/features/trips/widgets/trip_ports_section.dart` -> optional departure/arrival port + "same as departure" checkbox (saves on change)
- `lib/features/trips/logic/assign_trip_action.dart` -> dialog to assign the selection to a trip (pick/create)
- `lib/features/trips/logic/export_trip.dart` -> exports/shares trips as .ddb (trip+ports+dives+buddies+cylinders+tags, optional profiles; name Year-Name-PanDive)
- `lib/features/trips/logic/trip_route.dart` -> tripRoute: the trip's sites in the order they were first visited, for the map
- `lib/features/trips/widgets/export_trips_dialog.dart` -> confirmation: trip list + "also export profiles" checkbox (off)

### sites
- `lib/features/sites/screens/sites_tab.dart` -> site list: tap = info; icon on the right = dives; multi-select (export JSON / delete)
- `lib/features/sites/screens/import_sites_screen.dart` -> JSON import preview (update-only/+new mode, per-row checkbox, add/modify color, confirms count)
- `lib/features/sites/logic/site_import.dart` -> JSON import plan (add/modify, null doesn't overwrite) + applySiteImport
- `lib/features/sites/logic/export_sites.dart` -> exports sites to JSON and shares (sitesToJson/writeSitesJson, JSON generated in another isolate; shared or saved with shareOrSaveFile)
- `lib/features/sites/screens/site_picker_screen.dart` -> pick a site for a dive (grouped list) or create a new one
- `lib/features/sites/screens/site_info_screen.dart` -> site info (fields, notes, tags, edit/delete, swipe between sites)
- `lib/features/sites/screens/site_edit_screen.dart` -> add/edit site (fields + GPS location + tags + notes)
- `lib/features/sites/logic/find_place.dart` -> findPlace: coordinates of a place by name (Nominatim)
- `lib/features/sites/screens/sites_map_screen.dart` -> viewer of all sites with coords (markers -> view dives); for a trip also its ports (boat markers, unnumbered) and the dives' ports
- `lib/features/sites/widgets/sites_grouped_list.dart` -> list grouped by country (collapse/search by name/country/region/tags/notes/sort by dives); filterSites = the search filter, also used by "select all"
- `lib/features/sites/widgets/site_tile.dart` -> site row (avatar, region · dive count, tag chips, dives icon)

### stats
- `lib/features/stats/screens/stats_tab.dart` -> global logbook stats tab
- `lib/features/stats/screens/selection_stats_screen.dart` -> stats for a selection of dives only
- `lib/features/stats/widgets/stats_view.dart` -> reusable view (cards + bars, year/month/week selector; records in global)
- `lib/features/stats/widgets/records_card.dart` -> personal records card (tappable -> opens the dive) + next milestone
- `lib/features/stats/widgets/period_bars.dart` -> PeriodBars: label/value bars
- `lib/features/stats/widgets/stats_buckets.dart` -> group dates by year/month/week (ISO)

### dive_computer
- `lib/features/dive_computer/logic/computer_action.dart` -> ComputerAction: what to ask the computer for (new dives, recent N, all, mark as imported)
- `lib/features/dive_computer/screens/computer_pick_screen.dart` -> "Dive transfer": tap=download; menu (recent N/all/mark/delete); Search
- `lib/features/dive_computer/screens/scan_screen.dart` -> BLE scan; checks each name against libdivecomputer (unsupported ones greyed, tap shows a notice); on pick, offers to save (checkbox)
- `lib/features/dive_computer/screens/download_screen.dart` -> runComputerAction (opens it); checks permission and Bluetooth, downloads and shows the dives
- `lib/features/dive_computer/widgets/scan_widgets.dart` -> device row (greyed + note if not supported), not-supported dialog, error view, action sheet (download/mark)
- `lib/features/dive_computer/widgets/download_progress.dart` -> circular progress indicator with %
- `lib/features/dive_computer/widgets/downloaded_dive_tile.dart` -> downloaded dive row
- `lib/features/dive_computer/widgets/baseline_done.dart` -> "mark as already imported" confirmation
- `lib/features/dive_computer/widgets/download_result_list.dart` -> selectable list (pick what to save) + mark all
- `lib/features/dive_computer/logic/download_items.dart` -> builds items (new+pending) and applies the selection (chunked transactions + progress)

### equipment (dive / cylinder types)
- `lib/features/equipment/screens/equipment_tab.dart` -> hub: dive types + cylinder types
- `lib/features/dive_types/screens/dive_types_screen.dart` -> dive type list (cylinders · #tags summary, notes)
- `lib/features/dive_types/screens/dive_type_edit_screen.dart` -> create/edit type (name + tags + notes + cylinders)
- `lib/features/dive_types/widgets/dive_type_picker_field.dart` -> field (with the picked type's notes) + picker sheet for dive type
- `lib/features/tank_presets/screens/tank_presets_screen.dart` -> cylinder type management (presets)
- `lib/features/tank_presets/widgets/tank_preset_sheet.dart` -> create/edit cylinder type sheet
- `lib/features/tank_presets/widgets/tank_size_row.dart` -> litres field + aluminium/steel selector (cylinder and preset sheets)
- `lib/features/tank_presets/widgets/tank_edit_sheet.dart` -> sheet to add/edit a cylinder

Native (outside lib/), same channels `pandive/dc`, `pandive/dc/scan`,
`pandive/dc/progress` on both platforms:
- `native/pandive_dc_core.{c,h}` -> shared core over libdivecomputer (matchName, download to JSON; I/O via `pdc_io_t`)
- Android: `android/app/src/main/kotlin/org/drslump/pandive/` (DiveComputer,
  BleScanner, BleConnection, GattOpGate = one GATT op at a time, DebugLog = saves the download log to a file, MainActivity) and `android/app/src/main/cpp/pandive_dc.c`
  (JNI adapter for the core).
- Linux: `linux/runner/dc/dc_plugin.c` (MethodChannel + progress + download thread),
  `dc_scanner.c` (BlueZ scan), `bluez_ble.c` (GATT connection over D-Bus),
  `bluez.c` (what both share: BlueZ objects, adapter, discovery);
  `linux/ldc/libdivecomputer.a` (static, `make ldc-linux`).
