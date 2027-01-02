// A page of Nexus's own shows a student's things only while the school's word for it holds (src/guard.js: a few minutes, and not one longer). While the page
// is looked at, the school is asked again before that runs out. When the word is gone, by time, by signing out or because a tab left the school, the page is
// covered at once and takes no input. The same student named again: the cover goes, what was being written is still there, and what could not be saved
// is saved. Anybody else, or nobody: what was open is thrown away, unsaved words with it, so they reach no other student. They exist in this page only.
(function (root) {
  'use strict';
  const HELD = 'data-held', SAID = 'nx:said', AGAIN = 10000, EARLY = 60000;
  /** What writes for the account that is open. Refused for want of the school's word, it waits here and is sent again for the same student. */
  /** Looking around in Community is nobody's in particular; what somebody published belongs to one student. */
  const LOOKS = new Set(['shelf', 'find', 'report', 'used']);
  const WRITES = new Set(['nxOp', 'nxCal', 'nxCover', 'nxPicture', 'nxCoverArt', 'nxAdoptLegacy', 'nxRestore', 'nxShare', 'nxClearCollected']), CLAIMS = new Set([...WRITES, 'nxBackup', 'nxSnapshot', 'nxFacts', 'nxSweepImages', 'nxFeedback']);
  /**
   * type: what the worker is asked ('nxWho' for a page of its own, 'nxStand' for a frame). start: { scope, left } when the worker has just said it.
   * redraw(): it is another account now, or none, or the first. covered(): a search window simply goes. resumed(): uncovered, for what came in meanwhile.
   */
  function keep({ doc, host, send, type, start, redraw, covered, resumed }) {
    let proven = start && start.scope ? start.scope : null, until = proven ? Date.now() + start.left : 0, held = false, turn = 0, next = 0, end = 0, over = null, focus = null, gone = false, waiting = [], unsure = false, y = 0;
    const own = type === 'nxWho', c = root.chrome, el = (tag, cls, ...kids) => { const e = doc.createElement(tag); if (cls) e.className = cls; e.append(...kids); return e; };
    const words = () => (waiting.length ? 'Not saved yet. ' : '') + (unsure ? 'Nexus can’t tell who’s signed in to Schoology right now.' + (waiting.length ? ' It’ll save once Schoology says who you are again. Keep this page open.' : ' It’ll try again by itself. What you were writing is still here.') : 'Asking Schoology who is signed in…');
    /** Only while something is unsaved: the browser then asks before the page is closed. */
    const leaving = (e) => e.preventDefault();
    function cover() {
      if (!over) {
        const say = el('p'), again = el('button', 'btn', 'Try again'); again.type = 'button'; again.addEventListener('click', () => look()); over = el('div', 'nx-held', el('div', 'card stack', say, again)); over.setAttribute('role', 'status'); over.say = say; over.again = again;
        const css = el('style'); css.textContent = `[${HELD}]>:not(.nx-held),[${HELD}]>:not(.nx-held) *{visibility:hidden!important}.nx-held{position:fixed;inset:0;display:grid;place-items:start center;padding:16px;z-index:2147483600;animation:nx-held 1ms .4s both}@keyframes nx-held{from{opacity:0}to{opacity:1}}`; over.append(css);
        const at = (host.getRootNode && host.getRootNode().activeElement) || doc.activeElement; focus = at && host.contains(at) ? at : null;
        host.setAttribute(HELD, ''); for (const x of host.children) if (!x.inert) { x.inert = true; x.setAttribute('data-was', ''); } over.style.paddingTop = Math.max(16, (focus ? focus.getBoundingClientRect().top : y) - 60) + 'px'; host.append(over);      // a frame may be far taller than what is seen of it
      }
      over.say.textContent = words(); over.again.style.display = unsure ? '' : 'none';
    }
    function open() { if (!over) return; over.remove(); over = null; host.removeAttribute(HELD); for (const x of host.querySelectorAll(':scope>[data-was]')) { x.inert = false; x.removeAttribute('data-was'); } }
    function hold() { const first = !held; held = true; cover(); if (first && covered) covered(); }
    function plan(ms) { clearTimeout(next); next = setTimeout(() => { if (!doc.hidden) look(); }, ms); }
    function become(now, left) {
      unsure = false; until = Date.now() + left; clearTimeout(end); if (now && Number.isFinite(left)) end = setTimeout(late, left);
      const same = now === proven, was = held; held = false; open();
      if (!same) { proven = now; const drop = waiting; waiting = []; root.removeEventListener('beforeunload', leaving); for (const w of drop) w.done({ ok: false, error: 'This didn’t save because you’re signed out or in a different account now.' }); redraw(); }
      else if (was) { if (focus && focus.isConnected) focus.focus({ preventScroll: true }); const l = waiting; waiting = []; root.removeEventListener('beforeunload', leaving); (async () => { for (const w of l) w.done(await write(w.m, w.tries + 1)); if (resumed && !held) resumed(); })(); }
      if (now === undefined) clearTimeout(next); else plan(now ? Math.max(AGAIN, left - EARLY) : AGAIN);
    }
    /** The word is over. */
    function late() { if (gone || !proven) return; if (Date.now() < until) { clearTimeout(end); end = setTimeout(late, until - Date.now()); return; } hold(); if (!doc.hidden) look(); }
    async function look() {
      if (gone) return; const n = ++turn; clearTimeout(next); const r = await send({ type }).catch(() => null); if (gone || n !== turn) return;
      if (r && r.ok && r.none) return become(undefined, Infinity); if (r && r.ok && r.scope && r.left > 0) return become(r.scope, r.left); if (r && r.ok && r.gone) return become('', 0);
      if (proven === null) return become('', 0);      // never named: closed, and asked again
      if (r && r.ok) until = 0;      // the worker knows of no word that still holds
      if (proven && Date.now() >= until) { unsure = true; hold(); } plan(AGAIN);
    }
    async function write(m, tries = 0) {
      const r = await send((CLAIMS.has(m.type) || (m.type === 'nxCommunity' && !LOOKS.has(m.action))) && own && proven ? { ...m, as: proven } : m); if (!r || r.code !== 'unproven' || !WRITES.has(m.type) || gone || !proven || tries > 3) return r;
      return new Promise((done) => { waiting.push({ m, done, tries }); root.addEventListener('beforeunload', leaving); until = 0; hold(); look(); });
    }
    const seen = () => { if (proven && Date.now() >= until) hold(); if (!doc.hidden) look(); };
    const heard = (ch) => {
      if (['nx:locked', 'nx:scope', 'nx:idHosts'].some((k) => k in ch)) return look();
      if (!(SAID in ch) || !proven) return undefined; const [h, id] = proven.split('|'), now = (ch[SAID].newValue || {})[h];
      if (now && now.id === id) { if (held || !doc.hidden) look(); return undefined; } until = 0; hold(); if (!doc.hidden) look(); return undefined;
    };
    const point = (e) => { y = e.clientY; }; doc.addEventListener('pointermove', point, { passive: true });
    doc.addEventListener('visibilitychange', seen); c.storage.onChanged.addListener(heard);
    if (proven) { end = setTimeout(late, start.left); plan(Math.max(AGAIN, start.left - EARLY)); } else look();
    return { proven: () => (held ? null : proven), held: () => held, send: (m) => write(m), again() { if (proven && proven !== '') return look(); proven = null; redraw(); return look(); },
      destroy() { gone = true; clearTimeout(next); clearTimeout(end); doc.removeEventListener('pointermove', point); doc.removeEventListener('visibilitychange', seen); root.removeEventListener('beforeunload', leaving); c.storage.onChanged.removeListener(heard); open(); } };
  }
  root.NexusStand = { keep };
})(globalThis);
