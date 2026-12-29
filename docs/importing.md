# Importing dives into Pandive

Where you can import from, what each source brings and how to do it.
In every case:

- **Dives are never duplicated.** Dives already in the logbook are skipped, so
  re-importing the same file adds nothing. Dives in the trash don't count as
  "already there".
- **Numbering fixes itself** if automatic numbering is on (Settings → Dive
  numbering): imported dives land in their chronological place.

## Files received on WhatsApp, email, etc. (Android)

You don't need to find the file in the file picker. In WhatsApp (or the mail
app, Drive, a file manager…) tap the document and choose **Open with →
PanDive**, or use **Share → PanDive**. PanDive recognises the file by its
content and opens the right import: a `.ddb` opens its preview, the SSI CSV
or a Subsurface `.xml`/`.ssrf` or `.uddf` the list of dives to review, and the
sites JSON its preview.

(Documents received on WhatsApp are not saved to the gallery: they live in
WhatsApp's own folder, which is why the file picker doesn't show them.)

## Summary

| Source | Where | Profile | Time | Site | Buddies | Duplicates by |
|---|---|---|---|---|---|---|
| Dive computer (Bluetooth) | Dives → **+** → Dive transfer (computer) | ✅ | ✅ | — | — | date + time |
| Subsurface (`.xml` / `.ssrf`) / UDDF (`.uddf`) | Tools → Import from Subsurface / UDDF | ✅ | ✅ | ✅ (with GPS) | ✅ | date + time |
| SSI / MySSI (CSV) | Tools → Import from SSI (CSV) | ❌ | only if filled in | ✅ (no GPS) | ✅ | day + depth + duration (+ time) |
| Another Pandive/DiveMate logbook (`.ddb`) | Open the `.ddb` → Import options | ✅ | ✅ | ✅ | ✅ | date + time |
| Sites (JSON) | Tools → Import sites (JSON) | — | — | ✅ | — | name (+ country) |

**Surface interval:**

- **Dive computer**: worked out from the dive right before it **in your
  logbook**, not from the computer: if you leave a dive out (say a 2-minute
  bounce before the real dive), the interval counts from the last dive you
  actually have. The dive after a downloaded one is recounted too, if its
  interval was counted from the same earlier dive.
- **Subsurface / UDDF / another `.ddb`**: the file's own value, if it has
  one (UDDF `surfaceintervalbeforedive`, `<surfacetime>` in older Subsurface
  files, `Surfint` in a `.ddb`). Otherwise it stays empty.
- **SSI**: the CSV doesn't have it, so it stays empty.

Empty ones can be filled later with **Tools → Fill surface intervals** (see
[the SSI section](#what-is-not-imported-not-in-the-csv)).

## Dive computer (Bluetooth)

**Dives → + button** → *Dive transfer (computer)*. Pick the computer (any
model supported by libdivecomputer), download, and tick which dives to add.
It brings the full profile, temperatures, gases and deco data. This is the
most complete source.

## Subsurface (`.xml` / `.ssrf`) and UDDF (`.uddf`)

In Subsurface use **File → Export → Subsurface XML** (or take the `.ssrf`
file it saves your logbook in: it's the same XML with Subsurface's own
extension). **UDDF** files (from Subsurface, Shearwater, Suunto and other
logbooks) go through the same button.

- **Tools → Import from Subsurface / UDDF** shows the list of dives in the file:
  new ones in green (ticked) and, in amber, those at the same time as a dive
  already in your logbook, which are left out. Untick what you don't want and
  import.
- On the start screen (no logbook open), *Import from Subsurface* creates a
  new logbook with them.

It brings date and time, site (name, country and GPS coordinates), notes, buddies, tags,
cylinders (volume, mix and pressures), maximum and average depth, temperature,
dive computer model and profile.

## SSI / MySSI (CSV)

SSI lets you export your digital logbook from its website as a CSV file.

### How to

1. On the MySSI website, open the logbook and export it to **CSV**. Save the
   file on your phone or PC.
2. In Pandive: **side menu → Tools → Import from SSI (CSV)** and pick the
   file.
3. You get the **list of dives in the CSV** to review: new ones in green
   (ticked) and in amber the ones that seem to be in your logbook already
   (unticked; tick them if they aren't, matching is approximate). Untick
   anything you don't want.
   If some dives are already there, the **Fill in the dives you already
   have** switch ticks the amber ones and, instead of adding them again,
   completes the existing dive with the CSV data (see below).
4. **Import**: a bar shows progress and when it finishes you're back on the
   dive list, with the new dives.

It works with the CSV in any language. The header comes in your SSI account's
language, but Pandive reads columns by position, not by name.

### What gets imported

| CSV column | In Pandive |
|---|---|
| Dive # | Only to order dives on the same day. The final number comes from Pandive's numbering. |
| Dive site + Country | Dive site (reused if one with that name exists; created otherwise) |
| Date / Time | Date and, if filled in on MySSI, entry time |
| Specialty dive | One tag per specialty ("Nitrox, Deep Diving" → two tags) |
| Duration | Duration |
| Depth | Maximum depth, in metres. Converted if given in feet. |
| Buddy / Instructor / Center | MySSI packs three things here: **the people** (glued together with no separator, "Ana PérezLuis Gil": they are split and each becomes a buddy), **the center** ("POSIDONIA DIVE": a tag) and **the computer** ("Puck4": the Computer field) |
| Dive activity type, Dive type | The value almost every dive has ("Diving", "Recreational dive") is ignored because it adds nothing; the rest ("Deco dive", "Extended Range", "Education") become tags |

Accepted formats: dates like `15. Apr 2026`, `3 dic. 2025`, `15.04.2026` or
`2026-04-15`, with or without time, and with month names in English, Spanish,
Catalan, Basque, French, German, Italian, Portuguese and Dutch. Duration as
`56 min`, `1 h 5 min` or `1:05`. Depth as `21 m (69 ft)` or `69 ft (21 m)`.
Separator `,` or `;`.

### What is NOT imported (not in the CSV)

The SSI CSV is a summary. Even if you fill in more data on MySSI, the export
**does not include**:

- depth or temperature profile (no chart),
- water or air temperature, visibility, current,
- cylinder, gas, pressures or weights,
- notes or comments,
- site GPS coordinates,
- instructor or center signatures.

If you want that data, add it by editing the dive. If you have the profile
elsewhere (the dive computer or Subsurface), import it from there: the SSI
dive will be detected as a duplicate.

The surface interval isn't in the CSV either, but it can be worked out:
**Tools → Fill surface intervals** lists the dives that have none, each with
the time since the end of the previous dive. Untick the ones you want to
leave as they are and tap **Fill**. It works for any dive without a surface
interval, not only SSI ones (e.g. dives downloaded or imported before Pandive
filled it in). If the CSV had no times, the dives were placed at 12:00, so the
interval is only a guess: those rows are shown in amber and unticked (tick
them if a rough value is good enough).

### How duplicates are detected

Since the CSV almost never has the time, dives can't be compared by date and
time as with the other sources. A CSV row counts as **already there** if
that day has a dive with:

- similar maximum depth (±3 m), and
- similar duration (±6 min), and
- if the CSV has a time, a similar time (±90 min).

If there are several candidates, the closest one is matched. The margins were
tuned with a real export of 309 dives against a logbook of 732: two divers'
computers differ by 2–3 m and a few minutes, and the MySSI time can be ~1 h
off from the computer's (time zone). This way dives you already downloaded
from the computer aren't duplicated, and re-importing the same CSV adds
nothing.

### Filling in dives you already have

Typical case: you downloaded the dives from the computer (profile,
cylinders, exact depth and time) but the site, buddies and center are only
on MySSI. With **Fill in the dives you already have** on, each ticked amber
row completes the dive it was matched with:

- **site** (and country), **depth**, **duration** and **computer**: only if
  the dive has none;
- **buddies** and **tags** (specialty, center…): added to the ones it
  already has.

Nothing else changes: the profile, cylinders, date and time, depth and
duration it already had, comments and everything else stay as they are.
Green rows are still added as new dives.

### Time of dives with no time

Dives with no time get **12:00**, plus 1 minute for each further dive on the
same day, in SSI number order. If you already had another dive with a real
time that day, their order may be wrong: fix the time by editing the dive and
the numbering rearranges itself.

### Known limitations

- If SSI changed the column order, or changed it for some language, the import
  would read the fields wrong. So far it has only been tested with Spanish
  exports.
- Glued names are split where a lowercase letter is followed by an uppercase
  one: a surname like "McDonald" would be split in two. Fix it by editing the
  buddy.
- Telling the center from the computer depends on how MySSI places tabs in
  that cell. If that changes, one of them may end up in the wrong place.
- The SSI dive number is not kept: Pandive uses its own numbering (Settings →
  Dive numbering).
- Two dives on the same day with a nearly identical profile and no time in the
  CSV may both match the one you already had, and not be imported. If one is
  missing, create it by hand.

## Another logbook (Pandive or DiveMate `.ddb`)

Open a `.ddb` file from another app (for example from the file manager or an
attachment, with *Open with… Pandive*). It is previewed read-only, and the
**Import options** button offers:

- **Fill my dives from this logbook**: sets the dive site of your dives from
  the same dives (same day, at most one hour apart) in a buddy's logbook, and
  adds the buddy you choose. Nothing else of your dives is touched. Also in
  Tools → *Fill dives from a buddy's logbook*.
- **Select dives to import**: copies the dives you pick with all their data
  (profile, gas and deco, site, port, buddies, tags, cylinders, weight,
  notes…). The ones you already have are flagged and skipped.
- **Replace my database with this one**: switches to using that file as your
  logbook.

## Sites (JSON)

**Tools → Import sites (JSON)** imports a file exported from Pandive. You can
choose to only update existing sites, or to update them and also add new ones.

To get that file:

- **All sites**: Tools → *Export sites (JSON)*.
- **Only some**: in *Sites*, long-press one to enter selection mode, tick the
  ones you want (or use *Select all*, which ticks the ones visible with the
  current search) and tap the share icon.

On the phone this opens the share sheet; on the PC, a *Save as…* dialog.

## Site coordinates (DiveMate format)

DiveMate saves coordinates as degrees, minutes and seconds (`41°43'18.84"N`);
Pandive reads that and decimal degrees (`41.721900`) alike. When you add or
edit a site, its coordinates are saved in the format most of your sites
already use, so a DiveMate logbook stays readable in DiveMate.

**Tools → Coordinate format** shows how many sites use each format and
converts them all to decimal or to DiveMate's format. Keep DiveMate's format
if you still open the logbook in DiveMate.
