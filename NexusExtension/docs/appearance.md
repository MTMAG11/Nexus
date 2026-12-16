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
| Appearance Studio and library browser | `src/ui/views-studio.js` |
| Built-in pictures | `src/core/media.js` |

A new screen takes the theme by using those variables and the shared classes (`card`, `btn`, `list`, `tabs`).

## Presets
Nexus Light, Nexus Dark, Nexus Midnight, Nexus Rose, Forest and Ocean are the earlier looks under their earlier ids.
Minimal, Retro, Terminal, Paper, Midnight (OLED), Pastel, Y2K, Glass, Blueprint and Brutalist are new. Inside
Schoology's own pages (Enhanced and Redesigned) a theme's colours are applied to the page; the shapes and textures
apply to Nexus's own panels and screens.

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
