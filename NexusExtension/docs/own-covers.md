# Private covers

`own/` in this folder holds covers for one computer only. Git ignores it, and `scripts/package.sh` leaves it out of every package, since nobody checked whether that artwork may be passed on. `own/covers.json` lists the sets; without the folder the extension behaves as if there were none. A cover chosen from it shows the class's usual picture where the folder is missing.

The same file may hold `themes`: theme files as in `docs/theme-format.md` with an `id` that starts with `own-`. They are checked like an imported theme and stand first in Studio › Themes. Where the folder is missing, a chosen one falls back to Nexus Light.
