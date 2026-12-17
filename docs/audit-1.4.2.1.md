# Audit notes, 1.4.2.1

- Time zone root cause: two clocks. Home's heading and mini calendar read the browser clock (`new Date(ctx.now)`), while Next 7 days,
  the calendar, the Day Line and deadlines read the school clock (`ctx.offset`). Three `A.select` calls also omitted the offset.
  Fixed at the source; `NexusAssignments.clockNote` reports when school and device days differ. Tested across DST, midnight
  boundaries and UTC+14 to UTC-11. Not yet done: Nexus Desk's dashboard heading still uses the Mac's clock.
- What-if: pure calculation in `core/whatif.js`; page part in `page/whatif.js`, mounted only on `/grades/grades`. It writes nothing.
- Colours: `setCourse` normalises to `#rrggbb` or clears; recent colours are a setting and travel in backups.
- Not verifiable here: behaviour on the owner's live Schoology page (tests use a made-up report in the shape of the page).
