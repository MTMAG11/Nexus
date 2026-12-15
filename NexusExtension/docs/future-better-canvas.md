# Future ideas inspired by Better Canvas (research only)

Status: **not built**. Nothing here is part of V1.0.2. This is a feature comparison to guide later work.

## Licence and independence

The Better Canvas repository (<https://github.com/UseBetterCanvas/bettercanvas>, formerly under `ksucpea`) is licensed
under **AGPL-3.0 with an additional restriction: no commercial use**. Nexus must stay free to develop independently, so:

- **No Better Canvas source code, assets, branding, themes or text are copied into Nexus.** Ideas and behaviour that anyone
  can observe from using an extension are fine; code is not.
- Any future idea is implemented from our own design, against Schoology's pages, in our own code style.
- Do not paste its code into prompts, tickets or commits either. Take notes on behaviour, then design separately.
- If the owner ever wants to reuse something specific, get explicit permission from the author and re-check licence
  compatibility first.

## Comparison (from the public README and from using the product; not from copying code)

| Better Canvas feature | Nexus today (V1.0.2) | Possible Schoology adaptation |
|---|---|---|
| Dark mode, premade palettes, scheduling | Six themes plus system light/dark, custom themes | Auto light/dark by time of day |
| Dashboard card colours, names, images | Done: colour, icon, nickname, local picture or GIF | Remote picture links (see below) |
| Gradient / condensed cards | Not present | Compact card density option |
| Themes made by users | Export/import of colours only | A safe theme file with a preview before importing |
| Custom fonts | Theme font choice | More font choices |
| Assignments due list / better to-do | Done (dashboard To do, Assignments, Calendar) | Grouping by course colour |
| Dashboard grades | Estimated grades per course | Show only when Schoology provides them (see `gradebook-evidence.md`) |
| GPA calculator | Done | None needed |
| Reminders / notifications | Optional grade notifications | Due-soon reminders using the optional notifications permission |
| Dashboard notes | Per-assignment private notes | A free-form dashboard note |
| Preview assignments from the dashboard | Not present | A side panel preview from collected data |
| Works on any school's Canvas domain (custom domain list) | Only `*.schoology.com` | A user-managed list of school addresses, requested as an optional permission per site |

## Future animated and remote pictures (design notes)

1. **Local animated images**: done in V1.0.2 (a GIF up to 1 MB, chosen, dropped or pasted as a file).
2. **Direct HTTPS image links**: store only the link text. Show it with an `<img>` that sends no referrer. Accept only
   `https:` links, of limited length, with no embedded login. Never `data:`, `javascript:` or `http:`.
3. **Explicit opt-in**: a switch, off by default, that says plainly that the image host will see the student's IP address
   and browser type each time the card loads. Update the privacy text and any store disclosure before shipping it.
4. **Validation**: try to load the picture when it is pasted and say clearly if it fails.
5. **Theme import/export**: exported themes never include picture links, and imported themes are never allowed to set one.
6. **Reduced motion**: when the system asks for less motion, show the first frame or a still colour instead of a GIF.
7. **Limits**: cap how many remote pictures a page may load and the size of local ones, so a dashboard stays fast.

Findings about how Better Canvas handles this (observed, not copied): it needs no special permission and the browser loads
the picture straight from its host; links are not restricted to https, are not escaped, can arrive inside shared themes and
send the page address as a referrer. Nexus should be stricter on all four.

## Out of scope for now

- Canvas support (a separate product decision).
- Anything that needs new browser permissions beyond what V1.0.2 asks for.
