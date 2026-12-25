# The appearance library

One library in all products: **Themes**, **Artwork**, **My Library**. Settings that are not a picture to choose are kept apart, under "Fine-tune".

## What is in it
- 48 moving artworks in 8 collections (Cyberpunk, Pixel Worlds, Cosmic, Botanical, Retro Computing, Cozy, Atmospheric, Minimal Studio), and 32 themes
  made with them, four to a collection, beside the 16 plain ones. The 55 older pixel scenes and the drawn patterns keep their ids and stay available.
- Your own pictures (extension: at most 40; the apps: the 64 MB picture store), starred artwork and themes, saved themes.

## Where the artwork comes from
Every piece is original: a Metal shader in `Artwork/scenes/`, written for Nexus with AI assistance (see the README's disclosure) and rendered by
`Artwork/render.swift`. No picture, model, texture or footage from anywhere else is used, so nothing needs a licence or a credit.
`Artwork/catalog.json` names them, `Artwork/presets.py` makes the themes and refuses one whose text would read worse than 6:1 over its picture.

| Command | Makes |
|---|---|
| `python3 -I Artwork/pack.py [ids]` | renders, checks that the loop closes, packs for the extension and the apps |
| `python3 -I Artwork/pack.py --native [ids]` | only the apps' films and stills, from what is packed |
| `python3 -I Artwork/presets.py`, then `scripts/gen-builtin-themes.py` | the themes, for the extension and for Swift |

## Formats
800x320, 60 frames, 4 seconds. The extension has animated AVIF (6.3 MB for all, stills included). The apps have HEVC films, which hardware decodes,
and AVIF stills (9.2 MB): the frames of one AVIF loop held in memory would be about 60 MB. A film is open only while its picture is on screen, in a window,
with the app in front, and never with Reduce Motion or Low Power Mode. Stills are decoded one at a time on a queue of their own: decoding a grid
of them in Swift tasks used every thread the decoder itself waits for, and the pictures never came (`ArtFilesTests`).

## What syncs
Theme, tweaks, covers with their crop, and stars (`app:look|starred`). Own pictures sync when a course shows them. Trying a theme on saves nothing.

## GIF search: not built
Checked 2026-12-25. Tenor's API closed on 2026-06-30. GIPHY needs a key and an agreement for production use. Klipy, the usual replacement, needs a
key and is paid for by advertising. Openverse is open, but limits anonymous use and forbids scraping. Any of them would send a student's searches to another
company. The extension still takes a pasted GIF link after asking. A search needs the owner to choose a provider and register for a key.
