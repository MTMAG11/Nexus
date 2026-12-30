# The appearance library

One library in all products: **Themes**, **Artwork**, **My Library**. Settings that are not a picture to choose are kept apart, under "Fine-tune".

## What is in it
- 48 moving artworks in 8 collections (Cyberpunk, Pixel Worlds, Cosmic, Botanical, Retro Computing, Cozy, Atmospheric, Minimal Studio), and 32 themes
  made with them, four to a collection, beside the 16 plain ones. The 55 older pixel scenes and the drawn patterns keep their ids and stay available.
- Your own pictures (extension: at most 40; the apps: the 64 MB picture store), starred artwork and themes (Favorites, the first filter, once there is one), saved themes.
- A course nobody chose a picture for gets the same one in Courses, on Today, on Desk and in the redesigned Schoology. One somebody chose always wins and is shared.

## Where the artwork comes from
**Floating World** is the exception: eight prints by Hokusai and Hiroshige, public domain, from the Cleveland Museum of Art's open collection, set in motion by us. Each source and its terms: `artwork-sources.md`.
**The living sets** (Pop-up, Nocturne, Marbled, Stained glass, Observatory, Overprint; 48 scenes) are drawn by the browser in the extension (`src/ui/art-*.js`). The apps carry films of them, eight seconds long at 15 frames,
made by `Artwork/living.py` from the same drawings: run it again after changing one. A course beyond the eighth wears another scene of the set in an app than in the browser, because there the browser draws one more in other colors.

Every other piece is original: a Metal shader in `Artwork/scenes/`, written for Nexus with AI assistance (see the README's disclosure) and rendered by
`Artwork/render.swift`. No picture, model, texture or footage from anywhere else is used in those, so they need no licence or credit.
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

## App icons
40 icons on ten shelves, all drawn in code (`Artwork/icons.py`), no letters or pictures from elsewhere. `Shared/Sources/NexusCore/Theme/AppIcons.swift` is what the apps know of them.

| Command | Makes |
|---|---|
| `python3 -I Artwork/icons.py` | the layered `.icon` documents of Icon Composer in `NexusMobile/App/Icons`, the list in Swift, the build setting that names the alternates |
| `python3 -I Artwork/icons.py pictures [ids]` | their pictures for the galleries, light and dark |
| `python3 -I Artwork/icons.py sheet DIR [ids]` | each in the six looks iOS gives them (Default, Dark, Clear and Tinted, light and dark), to look at |

- **iPhone:** native alternate icons, layers with Liquid Glass, own artwork for dark and for one colour. iOS shows its own notice at each change; that cannot be turned off without private interfaces.
- **No icons from outside the app:** iOS takes only icons that are inside the signed app (`setAlternateIconName` takes the name of one). There is no supported way to register a downloaded one or a photo, so own pictures are for the Mac only.
- **Size:** Xcode stores flattened copies of every icon beside its layers, about 2 MB each on a phone whatever is drawn. A test holds the number at 40.
- **Mac:** the Dock and the app switcher show the chosen icon while Desk is open (`NSApplication.applicationIconImage`), or a picture of one's own, moved and enlarged in a square. The picture is in Desk's data and its backups.
  Nothing is written into the app, whose signature covers its icon, so a closed Desk shows its own. The way around that is a Dock plug-in, code of ours that runs inside the Dock: not built.
- **Match the theme** picks the icon that goes with a theme; every built-in theme has one (tested).

## What syncs
Theme, tweaks, covers with their crop, and stars (`app:look|starred`). Own pictures sync when a course shows them. Trying a theme on saves nothing.

## GIF search: not built
Checked 2026-12-25. Tenor's API closed on 2026-06-30. GIPHY needs a key and an agreement for production use. Klipy, the usual replacement, needs a
key and is paid for by advertising. Openverse is open, but limits anonymous use and forbids scraping. Any of them would send a student's searches to another
company. The extension still takes a pasted GIF link after asking. A search needs the owner to choose a provider and register for a key.
