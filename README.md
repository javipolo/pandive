# Pandive 🐼🤿

A dive logbook for Android and Linux. Download your dives straight from your
dive computer over Bluetooth, keep them in a single file you own, and back it
up to your own Google Drive.

Pandive uses the same database format as **DiveMate** (`.ddb`), so you can open
an existing DiveMate logbook as is: no conversion needed.

## Features

- **Download from your dive computer** over Bluetooth LE: any model supported
  by [libdivecomputer](https://www.libdivecomputer.org/) (tested with
  Shearwater Peregrine/Perdix, Mares Puck 4 and Heinrichs Weikamp OSTC).
- **Full dive detail**: depth and temperature profile, gases, deco, cylinders
  and SAC.
- **Organize**: dive sites (with map and notes), buddies, tags, trips (with optional
  departure/arrival port, shown on the trip map), ports (also per dive),
  dive types (with notes for your gear setup) and cylinder presets, search and filters. Batch edits on a selection of dives
  (long-press): merge, adjust time, assign a trip, set or clear the dive
  type, set weight and suit, add or remove a tag.
- **Weight, suit and undersuit** carry over to each new dive, also downloaded
  ones (from the last dive of the same type, if any): only enter them when they
  change. Can be turned off in Settings.
- **Statistics** and personal records, overall or for any selection of dives.
- **Gas planner** for a quick "how much gas do I need" check.
- **Documents**: keep your certification cards and insurance with expiry
  reminders.
- **Import** from Subsurface (`.xml` / `.ssrf`), UDDF (`.uddf`), the SSI / MySSI CSV export and other
  DiveMate/Pandive logbooks; **export** to Subsurface, DiveMate (`.ddb`) and
  JSON (sites). A single dive can also be exported to **PDF**, with its
  profile, all its data and a map of the site (optionally with a table of the
  recorded samples), and its profile data to **CSV**; for both you choose the
  sample period (every recorded sample, or one every 30 s, 1 min, 5 min...). See [what each source brings](docs/importing.md).
- **Google Drive backup** (automatic, also in the background) and **sync
  between phone and PC**, without ever silently losing data.
- Large text by default, adjustable. Available in English, Spanish, Catalan,
  Basque and French.
- No photos, no account, no servers: your logbook is a single SQLite file.

## Install

### Android

Download the APK from the [Releases](https://github.com/javipolo/pandive/releases)
page and install it (you may need to allow installing apps from unknown
sources). Android 7.0 or newer.

**Updating**: PanDive checks GitHub for a newer release when it starts. If
there is one, a dot appears next to *About* in the side menu, where
*Download and install* fetches the new APK and opens Android's installer (the
first time Android asks you to allow PanDive to install apps). *About* also
links to the source code and to the releases page.

### Linux

There are no prebuilt packages yet: build it from source following the
[development guide](docs/DEVELOPMENT.md), then `make install-linux`.

Downloading from a dive computer uses the system Bluetooth (BlueZ); no root
needed. Usually no pairing is required. If a model needs it and the
connection fails, pair it once by hand:

```bash
bluetoothctl
[bluetooth]# scan le                   # put the computer in Bluetooth mode
[bluetooth]# pair AA:BB:CC:DD:EE:FF    # enter the PIN shown on the computer
[bluetooth]# trust AA:BB:CC:DD:EE:FF
[bluetooth]# quit
```

### Web (preview)

An experimental browser version runs at
<https://javipolo.github.io/pandive/> (or build it with `make web`, see the
[development guide](docs/DEVELOPMENT.md#web-build)). It opens a
`.ddb` and keeps it in the browser (until you clear the site data), or, with
*Restore my logbook from Google Drive*, the logbook your phone syncs (Backup / Sync › Sync between
devices): then your changes also go back to Drive. A file you open is read
inside your browser; it isn't uploaded anywhere.

## Getting started

1. On first launch Pandive creates an empty logbook. You can instead
   (**Settings → Change database**) open an existing DiveMate `.ddb`, import a
   Subsurface file, or *Restore my logbook from Google Drive* to get your newest synced
   logbook or backup (handy on a new phone).
2. **Dives → +** → *Dive transfer (computer)* to scan for your dive computer and
   download new dives.
3. **Menu → Backup / Sync** to connect your Google account. Backups go to a
   "Pandive Backups" folder; Pandive only sees the files it creates there.
   Turn on *Sync between devices* on each device to share the logbook between
   phone and PC. *Disconnect* only affects the device (or browser) you press it
   on; to cut off all of them, remove Pandive's access in your
   [Google account](https://myaccount.google.com/connections).

> If connecting Google fails on Android with "No stored state" or "User
> cancelled", your default browser (e.g. Brave) is losing the login redirect:
> use Chrome for that one step.

## Command line: pandive-cli

[pandive-cli](https://github.com/javipolo/pandive-cli) (`pandive-cli`, or the
short alias `pdive`) queries a Pandive or DiveMate `.ddb` logbook from the
terminal: list and filter dives and extract statistics without writing SQL.
It also comes as a small Python library.

```console
$ pdive list tank=24 period='last year'
```

Its query language supports `and` / `or` / `not`, parentheses, numeric and
date comparisons, `sort` and `limit`. For example, the ten most air-efficient
daytime dives of last year that were either caves or deeper than 30 m:

```console
$ pdive list '(tag=cave or depth>30) and not night and period="last year"' sort sac asc limit 10
```

## Privacy

PanDive has no server, analytics or tracking; your logbook stays on your
device and, if you connect it, in your own Google Drive. See the
[privacy policy](https://javipolo.github.io/pandive/privacy.html)
(source: `web/privacy.html`).

## Contributing

Bug reports and pull requests are welcome. To build Pandive or hack on it, see
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## License

Copyright (C) 2026 Javi Polo

Pandive is free software: you can redistribute it and/or modify it under the
terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. See [LICENSE](LICENSE) for the full text.

This license also applies to every earlier version of Pandive published in this
repository before the `LICENSE` file was added, including the v1.0.0 and v1.0.1
releases.

Pandive uses [libdivecomputer](https://www.libdivecomputer.org/) (LGPL-2.1 or
later) and other third-party libraries under their own licenses (BSD, MIT,
Apache-2.0, MPL-2.0), all compatible with GPL-3.0.
