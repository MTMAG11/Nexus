# The theme file, and what a community needs from it

Status: the file format and the checks are in extension 1.6.0. The community is **built and closed**:
[community.md](community.md). This page holds what a file is, so that nothing students already have needs changing. The larger idea of packs
that carry their own artwork is in [theme-packs.md](theme-packs.md).

## The file
`*.nexus-theme.json`, at most 200 KB, made by Customize › Themes › Export and read by Import. No account is involved at either end.

| Field | What it holds |
| --- | --- |
| `format`, `version` | `nexus-theme`, `2`. Version 1 files are still read. |
| `name`, `base` | The name (60 characters) and `light` or `dark`. |
| `colors`, `density`, `font`, `headingFont`, sizes, `skin`, `texture`, the other choices | Values from the lists and ranges in `src/core/themes.js` (`COLOR_KEYS`, `NUMBERS`, `CHOICES`, `SKINS`, `FONTS`). |
| `covers` | The name of a set of artwork that ships with Nexus. Never a file or an address. |
| `about` | Optional: `by`, `from` (the theme it began as), `source`, `license` (one of `NexusThemes.LICENSES`), `made` (the Nexus version). |
| `needs` | Optional: abilities the reader must have (`NexusThemes.KNOWS`). |

Rules that must keep holding:
- **Data only.** `NexusThemes.validate` keeps the known fields and drops the rest. There is no field for code, CSS or an address, and text from
  a file is written as text. A picture of the student's own is never in an export.
- **Whole or not at all.** A wrong value refuses the file with a sentence saying which. An unknown `version` or `needs` says that Nexus must be
  updated. A field that is merely unknown is ignored, so a new optional field needs no new version.
- **A new id on every import**, so a file can never replace a theme that is already here.
- **Origin travels.** A theme taken from the community has `source` `nexus:<id>`. `about` survives saving, duplicating and exporting again. A theme with a named maker keeps that name when it is copied.
  Nexus never fills in `by`: a student's name leaves only if they write it themselves.
- `about` stays with the browser's copy; it is not part of what is synced with Nexus Desk, which does not know it.

## The gallery's source
`src/core/gallery.js` is the only place the interface asks for shared themes. A source answers in pages:

`find({ query, base, cursor })` gives `{ items, next }`, 24 at a time; `next` is `null` at the end. An item is
`{ id, rev, theme, by, license, tags }`, and every item passes `NexusGallery.check`, which runs the theme through the same validation as a file.
The sources are an empty list and, once it has an address, the Nexus service (`Cloud/src/community.js`), which runs the same check on its side. Until then the tab says that the gallery is not open yet.
The covers id `garden` means the painted gardens; `nocturne` the living night gardens. A file with `garden` and a `paint`, made before 2026-12-30, is read as `nocturne`.

## What the service adds, and must not change
| Matter | Intended interface |
| --- | --- |
| Listing | `GET /v1/themes?query=&base=&tag=&sort=&cursor=` gives `{ items, next }` as above. Reading needs no account and sends nothing about the student. |
| One theme | `GET /v1/themes/{id}/{rev}`: a revision never changes, so it can be cached for good, in the browser and at the edge. |
| Small pictures | Drawn by Nexus from the theme's values. The service stores none. |
| Artwork bundles | A separate, optional file named by its content hash, checked for type and size before use (theme-packs.md). A theme must look right without it. |
| Publishing | A deliberate act with a preview of exactly what is sent. Requires `license` and a statement that the work is the student's own. |
| Moderation | A new entry is `waiting` until a person has seen it. Names and tags are shown to others only after that. |
| Reporting | `POST /v1/reports {id, rev, reason}` from a list of reasons. A removed revision answers 410; copies already saved stay with their owners. |
| Network permission | The extension has none for this. Adding one is the owner's decision, with a privacy-policy change and a new agreement (`TERMS`). |

Not planned: feeds, messages, followers or public profiles.

## What stays on this device and what may follow the student
| Follows, when Nexus Desk is connected and sharing is on | Stays in this browser |
| --- | --- |
| Theme and its changes, saved themes, course names, colors and covers | Which parts of Home and the side bar show, and their order |
| | To-do options, "Keep when I change theme", earlier looks, `about` |

Everything in both columns is in the complete backup.
