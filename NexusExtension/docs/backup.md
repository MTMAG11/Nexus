# Backup and restore

Settings › Data and privacy › **Export complete backup** saves one file to your Downloads. Nothing is uploaded.

## What is in it
Grade history and recorded grade changes (including readings set aside from a removed course link), grades you entered,
GPA setup, grade scales and what-ifs, completion marks, prioritized (starred) assignments, notes, bookmarks, course names, colours, order and pictures
(GIFs byte for byte), the school calendar and period choices, courses you excluded, settings, themes and the background
picture. By default it holds the account that is signed in; tick the box to include other accounts saved in the browser.

Not in it: pages collected from Schoology and the saved grade report (a refresh reads them again), anything about signing
in, and the Nexus Desk link's state. **Export preferences only** is settings and themes, and is not a backup.

**With a password** (since 2026-12-31) the file is encrypted (`core/locked.js`: PBKDF2-SHA256 with 600,000 rounds, AES-256-GCM, format `nexus-extension-backup-locked`). At least eight characters; nobody can open it without them, us included. Without a password it is readable text with your private notes and grades, and the screen says so. Backups made before open as they did.

The Nexus account's key and token are in no backup.

From 1.3.6 the settings in a backup include theme changes, saved themes, palettes, library favourites and graph
choices; library covers are kept as their ids.

## Restoring
Choose the file under **Restore backup**. Nexus shows what is in it before anything changes. For a new install, sign in
to Schoology and let Nexus refresh once first; courses you excluded are only remembered once the course list exists.

- Restoring adds what is missing and never deletes. Grade history from both sides is kept, without duplicates.
- Where both have a value, you choose: keep this device's (the default; the newer note or grade wins) or use the file's.
- Each account's records stay under that account and appear only when it is signed in. Restoring signs nobody in.
- It never uncovers grades that are hidden on this device.
- It never switches grade history off, or switches on the Desk link, notifications or internet pictures.
- Everything is checked and then written in one step. If it does not fit or cannot be saved, nothing changes.

## Format
JSON: `format` `nexus-extension-backup`, `formatVersion` 1, `schema`, `product`, `createdAt`, `includes`, `settings`,
`background`, `idHosts` and `accounts` (`scope` as `host|userId`, `data`, `images` by content hash, `excludedCourses`).
Files are treated as untrusted: size and depth are limited, every value goes through the same checks as stored data,
pictures must really be pictures, and a newer format is refused.
