# Future ideas inspired by Better Canvas (research only)

Status: research. Image links and the cover editor from this study were built in V1.0.3; the rest is a plan.

## Licence and independence

The Better Canvas repository (<https://github.com/UseBetterCanvas/bettercanvas>, formerly under `ksucpea`) is licensed
under **AGPL-3.0 with an additional restriction: no commercial use**. Nexus must stay free to develop independently, so:

- **No Better Canvas source code, assets, branding, themes or text are copied into Nexus.** Ideas and behaviour that anyone
  can observe from using an extension are fine; code is not.
- Any future idea is implemented from our own design, against Schoology's pages, in our own code style.
- Do not paste its code into prompts, tickets or commits either. Take notes on behaviour, then design separately.
- If the owner ever wants to reuse something specific, get explicit permission from the author and re-check licence
  compatibility first.

## Licence check (re-verified for V1.0.3)

GitHub reports the repository as AGPL-3.0, and its README adds: commercial use is prohibited. That is not a standard
open-source licence, and it is not compatible with keeping Nexus free to take any direction. Nothing from it is copied.
V1.0.3 was designed from observed behaviour and its README feature list only.

## Comparison (feature list from its README and observed behaviour; no code reused)

| Better Canvas feature | Nexus status (V1.0.3) | Translates to Schoology? | Notes / future |
|---|---|---|---|
| Card colours and palettes | Done: colour per course, 10 swatches in the cover editor | Yes | More palettes later |
| Card images | **Improved in 1.0.3**: file, drop, paste or link; live preview; zoom, position, fill/whole, brightness, overlay | Yes | |
| Animated card images (GIF) | **Improved in 1.0.3**: up to 2 MB locally, or by link; animation preference; still fallback | Yes | Larger files by link |
| Image from a link | **New in 1.0.3**, stricter: https only, off until allowed, no referrer, never inside shared themes | Yes (verified on a synthetic page only) | Real Schoology policy unverified |
| Dark mode, premade palettes | Done: six themes plus system | Yes | |
| Dark mode scheduling | Not present (follows the system) | Yes | Candidate: time-of-day switch |
| Themes made by users | Safe, versioned file: colours, font, size only | Yes | In-app gallery needs a service: out of scope |
| Custom fonts | Five font families | Yes | Bundled fonts later |
| Condensed cards | Dashboard density option | Yes | |
| Gradient cards | Not present | Yes | Candidate: gradient colour in the cover editor |
| Background images | Done (theme background, not exported) | Yes | |
| Better to-do list, due list | Done (dashboard To do, Assignments, Calendar) | Yes, from collected data | Grouping by course colour |
| Dashboard notes | Per-assignment private notes | Yes | Free-form dashboard note |
| Dashboard grades | Estimated grades | Partly: only what Schoology shows | Official gradebook extraction is out of scope |
| GPA calculator | Done (high school and weights) | Yes | |
| Assignment reminders (browser-wide) | Optional grade notifications only | Yes | Due-soon reminders; optional permission |
| Preview assignments from the dashboard | Not present | Yes, from collected data | Side-panel preview |
| Customisable card links | Fixed three links | Yes | Choose which links a card shows |
| Works on any school domain | Only `*.schoology.com` | Needs per-site optional permission | Later |
| Remove sidebar logo etc. | Nav item hiding in settings | Yes | |

Canvas integration itself is not planned in this product line yet.

## What V1.0.3 did with this research

Implemented: image links, a real cover editor with preview and adjustments, larger local GIFs, animation preference,
safer sharing rules, What's new, diagnostics. Not implemented (recommended next, in order): gradient and time-of-day
themes, free-form dashboard note, due-soon reminders, choose-your-card-links.

## Remote pictures: design (implemented in V1.0.3)

See `docs/v1.0.3.md` and `docs/security-and-privacy.md`. The design written here earlier was followed: only the address
is stored, an `<img>` with no referrer draws it, https only with length limits, a default-off switch with a plain
explanation, no pictures in exported or imported themes, and a still fallback for reduced motion.

## Out of scope for now

- Canvas support (a separate product decision).
- Anything that needs new browser permissions beyond what V1.0.2 asks for.
