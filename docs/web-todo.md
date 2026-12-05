# Web version: what's missing

The web version is meant as a comfortable way to **edit the logbook from a
computer**; the phone app stays the main one. It already covers that: open a
`.ddb` or the Drive-synced logbook, edit, keep it in IndexedDB, and sync edits
back to Drive (see [Web build](DEVELOPMENT.md#web-build)).

This note lists what it would take to make it a full replacement, in case we
want that later. Nothing here is planned.

## Missing features (hidden behind `isWeb`)

1. **Download the `.ddb`** — without Drive sync the data lives only in the
   browser's IndexedDB, with no way out. Serialize the WASM database to bytes
   and trigger a browser download. Cheapest and most useful item.
2. **Imports** (Subsurface `.ssrf`, SSI CSV, sites JSON) — the parsers could
   work on bytes (`FilePicker` with `withData: true`, as the `.ddb` loader
   already does). Needs the tools screen to stop assuming file paths (its import/export
   section is hidden on web; the logbook-only tools are already shown).
3. **Export / share** (selected dives, profile image, sites, trips) — replace
   share sheets with browser downloads.
4. **Drive backup / restore** — only sync is shown. Restore already works from
   the load screen (it opens the newest of sync file and latest backup);
   writing backups would need the backup flow to use bytes instead of temp
   files.
5. **Documents** — stored as files on disk on native. Would need another
   storage (IndexedDB blobs or Drive only).
6. **Dive computer download** — needs Web Bluetooth plus libdivecomputer
   compiled to WASM with a custom BLE transport. Large effort; likely never
   worth it.

## Known limitations

- The Drive token lasts ~1 h and isn't stored: Connect again after expiry or
  on each visit. A longer session would need a backend for refresh tokens.
- Two tabs on the same logbook aren't coordinated (could use a
  `BroadcastChannel` or Web Locks to allow just one).
- Clearing the site data deletes the local logbook (the banner warns).
