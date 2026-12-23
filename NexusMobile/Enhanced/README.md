# Enhanced Schoology (prototype)

Schoology itself, with Nexus's look and tools, on an iPhone. It is the phone's counterpart of Nexus Extension; Nexus Mobile is the counterpart of Nexus Desk.

- `scripts/safari-extension.py` makes a Safari version from `NexusExtension/` as it is. No logic is copied: it adjusts the manifest and adds two small files from `Safari/`.
- `Safari/shim.js`: Safari has no offscreen documents, so the background page, which can read HTML itself, does that work.
- `Safari/phone.js`: a bottom bar instead of the side rail, and room for touch.
- `App/`: a small app that carries the Safari extension and can also open Schoology itself, running that same extension in its own web view (`WKWebExtension`, iOS 18.4).

`LAB=1` builds against the invented school in `lab/server.py`. Findings and limits: `docs/mobile-schoology.md`.
