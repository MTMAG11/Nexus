// The last thing that went wrong inside Nexus itself on this page, so that a report about a bug can say where. Kept in memory only, gone with the page,
// and never sent by itself: it is listed in the feedback form, and goes along if the student presses Send. It holds the kind of the error and the place
// in Nexus's own files; never the words of the error, which could name something of the student's.
(function (root) {
  'use strict';
  const KINDS = /^(?:Eval|Range|Reference|Syntax|Type|URI)?Error$/, LASTS = 30 * 60000; let held = null;
  /** "TypeError in ui/views-calendar.js:212", or nothing if none of Nexus's own files is in it. */
  function describe(e) {
    const places = [...String((e && e.stack) || '').matchAll(/chrome-extension:\/\/[a-p]{32}\/src\/([\w/-]{1,60}\.js):(\d{1,6})/g)].slice(0, 3).map((m) => m[1] + ':' + m[2]);
    return places.length ? `${KINDS.test(e.name) ? e.name : 'Error'} in ${places.join(' < ')}` : '';
  }
  function note(e, now = Date.now()) { const text = describe(e); if (text) held = { text, at: now }; return text; }
  const last = (now = Date.now()) => (held && now - held.at < LASTS ? held.text : '');
  if (root.addEventListener) { root.addEventListener('error', (e) => { note(e.error); }); root.addEventListener('unhandledrejection', (e) => { note(e.reason); }); }
  root.NexusTrouble = { describe, note, last, forget: () => { held = null; } };
})(globalThis);
