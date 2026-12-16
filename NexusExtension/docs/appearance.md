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

## Cover library
34 designs in 5 colourways (170 entries), of which 95 move. All are original artwork written as SVG in
`src/core/media.js`; there is no third-party material and no download. A course stores only `lib:<id>`, so ids are
permanent: add new ones, never rename or remove. They are animated SVG, not GIF files. Your own GIF, picture or link
works as before. Animation follows the "Animated covers" setting and the system's reduced-motion preference.

## Theme files
`{"format":"nexus-theme","version":2,...}`. Version 1 files still import. A file holds appearance only.
