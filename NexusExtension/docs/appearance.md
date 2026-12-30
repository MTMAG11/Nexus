# Appearance

## Layers
A screen is drawn from, in order: the base values, the chosen preset or saved theme, choices made everywhere (accent,
density and text size from earlier versions), then changes made to that theme. Course colours, covers and cover
settings are stored with the course, per account, and no theme changes them.

| Part | Where |
|---|---|
| Tokens, presets, palettes, validation, theme files | `src/core/themes.js` |
| Stored choices (`themeId`, `themeTweaks`, `customThemes`, `palettes`, `media`, `graph`) | `src/core/settings.js` |
| Shared stylesheet, which reads only `--nx-*` variables | `src/ui/styles.js` |
| What a preset looks like beyond colour (one "skin" each) | `src/ui/skins.js` |
| Saving, sliders and files of a theme | `src/ui/views-studio.js` |
| Built-in pictures | `src/core/media.js` |

A new screen takes the theme by using those variables and the shared classes (`card`, `btn`, `list`, `tabs`).

## Presets
Nexus Light, Nexus Dark, Nexus Midnight, Nexus Rose, Forest and Ocean are the earlier looks under their earlier ids.
Minimal, Retro, Terminal, Paper, Midnight (OLED), Pastel, Y2K, Glass, Blueprint and Brutalist are new. Inside
Schoology's own pages (Enhanced and Redesigned) a theme's colours are applied to the page; the shapes and textures
apply to Nexus's own panels and screens.

## Living artwork (1.5.0)

Six themes (Pop-up, Nocturne, Marbled, Overprint, Observatory, Stained Glass) wear pictures drawn on a canvas, not films.

- `core/live.js` is the catalog: collections, scenes, color sets. An id is `live-<collection>-<scene>`, with an optional color set. It draws nothing.
- `ui/stage.js` is the one clock. It draws only canvases that are on the screen of a visible tab: a lively picture 16 times a second, a quiet one 8, one that
  fills the page twice as often, half of that when the computer is slow. All move at the same moments, because putting the screen together is what costs. `LIVELY` and `CALM`
  in that file come from a measurement of every scene (`docs/performance.md`): a new scene is measured, not guessed. `NexusStage.front(el)` names what covers the page (the
  drawer). Pause, speed, "when pointed at", "never" and Reduce Motion are answered there. Call `NexusStage.adopt(host)` after inserting canvases.
- `ui/art-*.js` holds one theme's drawing each. Expensive parts (blur, paper, glass) are drawn once and kept. `tests/artwork.html` shows a collection by itself.
- `core/gallery.js` is where themes come from. A second source (a community service) would be registered there; a theme stays data, checked by the same import rules.
- Not in `Contracts/`: Desk and the phone show Light while such a theme is worn, and keep the choice.

## Customize and Studio (1.6.0)
One editor, `src/ui/views-make.js`, in two sizes. The draft is `ctx.ui.studio` (`themeId`, `tweaks`, `patch` for settings, `picks` and `covers`); the state of the
editor is `ctx.ui.make` (`tab`, `part`, `full`, `before`, undo and redo). `NexusViewsMake.open(ctx, tab, part, full)` opens it; an address opens it with `make: 'studio'` or the name of a tab.
- **Drawer:** the page itself wears the draft. **Studio:** from 1,000 px on, the page stands on a stage (`.stg > .stgpage`), scaled, and the tools wear plain Nexus (`neutral`). Narrower windows get the drawer.
- **By place:** `PARTS` says which subject a press on the page opens. `src/ui/views-parts.js` draws the parts of Home and the places of the bar: the same lists in Studio, the drawer and Settings.
- **Arrangement:** only through the functions of `src/core/settings.js`. Three columns, always; every part exactly once; what is hidden keeps its place.
- **Way back:** undo, Cancel, one chip for each change to a theme, and `settings.looks`, the last eight looks (`rememberLook`), written when a look is replaced.
- **Keep when I change theme:** `settings.keep`, groups of tweak keys in `KEEPS`.

## Picture library (1.3.8)
Three collections, each labelled for what it is. A course stores `lib:<id>` or an https address; ids are permanent.

- **Pixel art GIFs (58).** Original loops drawn by `scripts/pixel-art.py` into `src/media/pixel/` (a GIF and a still
  PNG each), 160 by 64, shown with crisp pixels. Ids are `px-<name>`. A course without a picture of its own shows one
  of them (Settings, Appearance turns that into plain colour lines); the scene it was given is remembered and backed up.
- **Patterns (34).** The SVG designs from 1.3.6, listed once each with their colour chosen separately (170 ids still
  work). Many move. They are not GIF files.
- **Public domain, online (30: 18 animated GIFs, 12 stills).** NASA imagery, CC0 animations and paintings on Wikimedia
  Commons, listed in `src/core/media.js` with credit, licence and file page. Nothing is requested until pictures from the
  internet are allowed. Offered for course covers, not backgrounds. Addresses can change at the source; a picture that
  stops loading falls back to the course colour.

Your own GIF, picture or link works as before. Animation follows the animation setting and reduced motion. Theming and
layout rules: [DESIGN.md](../../DESIGN.md).

## Theme files
`{"format":"nexus-theme","version":2,...}`. Version 1 files still import. A file holds appearance only.
Fields, origin and rules: [theme-format.md](../../docs/theme-format.md).
