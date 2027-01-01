// The pages that ask the Nexus service something: beta, community, feedback, status. No cookies, nothing kept but an unsent message in its own tab, and everything that comes back is put in as text.
(() => {
  'use strict';
  const at = document.querySelector('meta[name=nexus-service]').content + '/v1/', $ = (s, r = document) => r.querySelector(s), COLOR = /^#[0-9a-f]{6}$/i;
  const el = (tag, props = {}, ...kids) => { const e = document.createElement(tag); for (const [k, v] of Object.entries(props)) k in e ? (e[k] = v) : e.setAttribute(k, v); e.append(...kids.filter((k) => k !== null && k !== '')); return e; };
  const AWAY = () => (navigator.onLine === false ? 'This computer is offline.' : 'The Nexus service could not be reached. Some school networks block it, so it may work from another one, or later.');
  async function ask(path, body) {
    let r; try { r = await fetch(at + path, { method: body ? 'POST' : 'GET', headers: body ? { 'content-type': 'application/json' } : {}, body: body && JSON.stringify(body), credentials: 'omit', referrerPolicy: 'no-referrer', signal: AbortSignal.timeout(20000) }); } catch { throw new Error(AWAY()); }
    const v = await r.json().catch(() => null); if (r.ok && v) return v; throw new Error((v && v.error && v.error.message) || (r.status === 429 || r.status >= 500 ? 'The Nexus service is busy. Try again in a while.' : AWAY()));
  }
  const b64bytes = (n) => btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(n)))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=/g, '');
  const b64 = (s) => btoa(String.fromCharCode(...new TextEncoder().encode(s))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=/g, '');
  function theme(x) {
    const c = x.theme.colors, own = String(x.theme.covers || ''), m = el('span', { className: 'mini f-' + (/^[a-z]+$/.test(own) ? own : x.theme.base === 'dark' ? 'space' : 'horizon') }, el('i'), el('b'), el('b'), el('b'), el('b')); m.setAttribute('aria-hidden', 'true');
    for (const [k, v] of [['--b', c.bg], ['--s', c.sidebar || c.surface], ['--k', c.surface], ['--l', c.border], ['--a', c.accent], ['--x', c.text]]) if (COLOR.test(v)) m.style.setProperty(k, v);
    const by = [x.by && 'By ' + x.by, x.license].filter(Boolean).join(' · '), save = el('button', { className: 'text-button', type: 'button', textContent: 'Save the file' }); save.setAttribute('aria-label', 'Save the file of ' + x.theme.name);
    save.onclick = () => { const u = URL.createObjectURL(new Blob([JSON.stringify(x.theme, null, 1)], { type: 'application/json' })), a = el('a', { href: u, download: x.theme.name.replace(/[^\w-]+/g, '-') + '.nexus-theme.json' }); a.click(); setTimeout(() => URL.revokeObjectURL(u), 1000); };
    return el('li', {}, el('a', { href: 'demo/index.html?wear=' + b64(JSON.stringify(x.theme)) }, m, el('span', {}, x.theme.name)), el('p', { className: 'by' }, by, by ? ' · ' : '', save));
  }
  const clock = (n) => `${Math.floor(n / 60) % 12 || 12}:${String(n % 60).padStart(2, '0')}`, day = (s) => new Date(s + 'T12:00').toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' });
  function school(x) {
    const p = x.plan, s = p.school, table = el('table', {}, el('thead', {}, el('tr', {}, el('th', { scope: 'col' }, 'Day'), el('th', { scope: 'col' }, 'Times'))), el('tbody', {}, ...p.days.map(([n, l]) => el('tr', {}, el('th', { scope: 'row' }, n), el('td', {}, l.map((b) => `${b[0]} ${clock(b[2])}–${clock(b[3])}`).join(', ')))))), off = p.closed.map(([n, a, b]) => `${n}, ${day(a)}${b && b !== a ? ' to ' + day(b) : ''}`);
    return el('li', {}, el('details', {}, el('summary', {}, s.name + (s.part ? ', ' + s.part : ''), el('span', {}, `${s.city}, ${s.region} · ${x.year} · ${p.days.length} ${p.days.length === 1 ? 'kind of day' : 'days'}`)), el('p', {}, `${day(p.start)} to ${day(p.end)}`), table, off.length ? el('p', {}, 'No school: ' + off.join('; ')) : ''));
  }
  const NONE = { themes: ['No themes have been shared yet.', 'No theme like that.'], schedules: ['No schools have been shared yet.', 'That school is not here yet. In Nexus you can be the one who adds it.'] };
  for (const f of document.querySelectorAll('[data-find]')) {
    const what = f.dataset.find, list = $(`[data-list=${what}]`), say = $(`[data-say=${what}]`), more = $(`[data-more=${what}]`), q = $('input', f), base = $('select', f); let next = '', turn = 0, wait = 0;
    const load = async (fresh) => {
      const mine = ++turn; if (fresh) next = ''; more.disabled = true;
      try { const r = await ask(`${what}?` + new URLSearchParams({ query: q.value.trim(), ...(base ? { base: base.value } : {}), cursor: next })); if (mine !== turn) return; const l = r.items.map(what === 'themes' ? theme : school); fresh ? list.replaceChildren(...l) : list.append(...l); next = r.next || ''; more.hidden = !next; say.textContent = list.children.length ? '' : NONE[what][q.value.trim() || (base && base.value) ? 1 : 0]; if (!fresh && l[0]) $('a,summary', l[0]).focus(); }
      catch (e) { if (mine === turn) say.textContent = e.message; } finally { more.disabled = false; }
    };
    f.onsubmit = (e) => { e.preventDefault(); load(true); }; q.oninput = () => { clearTimeout(wait); wait = setTimeout(() => load(true), 350); }; if (base) base.onchange = () => load(true); more.onclick = () => load(false); load(true);
  }
  const form = $('[data-feedback]');
  if (form) {
    const say = $('[data-say=feedback]'), text = $('#text'), contact = $('#contact'), send = $('button.button', form), write = $('#write');
    const tell = (t, bad) => { say.setAttribute('role', bad ? 'alert' : 'status'); say.classList.toggle('bad', !!bad); say.textContent = t; };
    // Which browser and system: the only thing about the visitor's computer that goes along, and it is shown above the button.
    const n = navigator, d = n.userAgentData, old = /(Edg|OPR|Firefox|Chrome|Version)\/(\d+)/.exec(n.userAgent) || [], OLD = { Edg: 'Edge', OPR: 'Opera', Version: 'Safari' }, sys = { platform: (d && d.platform) || (/iPhone|iPad|Android|Windows|Mac OS|CrOS|Linux/.exec(n.userAgent) || [''])[0].replace('Mac OS', 'macOS').replace('CrOS', 'Chrome OS'), browser: old[1] ? `${OLD[old[1]] || old[1]} ${old[2]}` : '' };
    const tidy = (v) => String(v || '').replace(/(\.0)+$/, ''), along = () => { $('[data-along]').textContent = 'Sent with it: ' + ['that it came from the website', sys.browser, sys.platform, 'the time'].filter(Boolean).join(', ') + '.'; }; along();
    const known = d && d.getHighEntropyValues ? d.getHighEntropyValues(['platformVersion']).then((m) => { const v = parseInt(m.platformVersion, 10); sys.platform = [d.platform, d.platform === 'Windows' ? (v >= 13 ? '11' : v ? '10' : '') : tidy(m.platformVersion)].filter(Boolean).join(' '); along(); }).catch(() => {}) : Promise.resolve();
    // What was written survives a reload and a service that is away: in this tab only, gone when it is closed or once it was sent. The address is not kept.
    const KEEP = 'nexus-feedback', parts = { text, area: $('#area'), version: $('#version') }, kept = (v) => { try { if (v === undefined) return JSON.parse(sessionStorage.getItem(KEEP) || '{}'); v ? sessionStorage.setItem(KEEP, JSON.stringify(v)) : sessionStorage.removeItem(KEEP); } catch { /* this browser keeps nothing: then the form alone does */ } return {}; };
    { const was = kept(); for (const [k, x] of Object.entries(parts)) if (typeof was[k] === 'string') x.value = was[k]; const one = [...form.elements.kind].find((x) => x.value === was.kind); if (one) one.checked = true; }
    form.addEventListener('input', () => kept({ kind: form.elements.kind.value, ...Object.fromEntries(Object.entries(parts).map(([k, x]) => [k, x.value])) }));
    contact.oninput = () => { const on = !!contact.value.trim(); $('[data-write]').hidden = !on; if (!on) write.checked = false; };
    const key = document.documentElement.dataset.person; let check = '', last = '', id = '', receipt = ''; const again = () => { check = ''; if (globalThis.turnstile) turnstile.reset(); };
    if (key) addEventListener('load', () => { if (globalThis.turnstile) turnstile.render('[data-person]', { sitekey: key, action: 'feedback', callback: (t) => { check = t; }, 'expired-callback': () => { check = ''; }, 'error-callback': () => { check = ''; tell('The check that you are a person could not load. Reload the page, or send it from Nexus itself.', true); } }); else tell('The check that you are a person could not load. Reload the page, or send it from Nexus itself.', true); });
    form.onsubmit = async (e) => {
      e.preventDefault(); const stop = (t, at) => { tell(t, true); if (at) at.focus(); }, words = text.value.trim(), way = contact.value.trim(), version = $('#version').value.trim();
      if (words.length < 5) return stop('Write a few words first.', text); if (version && !/^\d+(\.\d+){0,3}$/.test(version)) return stop('A version looks like 1.5.0. Correct it, or leave it empty.', $('#version'));
      if (way && !/^[^\s@<>()",;:]+@[^\s@]+\.[^\s@.]+$/.test(way)) return stop('That does not look like an email address. Correct it, or leave it empty.', contact); if (way && !write.checked) return stop('Tick the box under your address, or leave the address out.', write); if (key && !check) return stop('Wait for the check above the button, then press Send again.');
      const all = [...form.elements], lock = (on) => { for (const x of all) x.disabled = on; }; lock(true); send.textContent = 'Sending…'; tell(''); await known;
      const item = { product: 'website', kind: form.elements.kind.value, area: $('#area').value, version, text: words, contact: way, platform: sys.platform, about: { browser: sys.browser } }, same = JSON.stringify(item);
      // Tried again after a lost answer it is the same report, and arrives once. Changed in between, it is another.
      if (last !== same) { last = same; id = [...crypto.getRandomValues(new Uint8Array(16))].map((x) => x.toString(16).padStart(2, '0')).join(''); receipt = b64bytes(32); }
      try { await ask('feedback', { id, receipt, ...item, check }); kept(null); form.replaceChildren(el('div', { role: 'status', tabIndex: -1 }, el('h2', {}, 'It arrived. Thank you.'), el('p', {}, way ? 'I read all of these. If I have an answer I’ll send it to the address you gave.' : 'I read all of these.')), ownCode(`${id}.${receipt}`)); form.firstChild.focus(); }
      catch (er) { lock(false); send.textContent = 'Try again'; again(); stop(`Not sent. ${er.message} What you wrote is still here.`, send); }
    };
  }
  // The code a report is known by: its number and its receipt. It goes in a header, never into an address, and is not kept by this page.
  function ownCode(code) {
    const said = el('p', { role: 'status' }), box = el('textarea', { rows: 4, readOnly: true, value: code, spellcheck: false, className: 'code' }); box.setAttribute('aria-label', 'Code of this report');
    return el('div', {}, el('h2', {}, 'Keep this code'), el('p', {}, 'If you want to see my answer or delete this later, you need this code. This page doesn’t save it and I can’t send it to you again. Don’t share it, because anyone who has it can do the same.'), box,
      el('p', {}, el('button', { className: 'button', type: 'button', textContent: 'Copy the code', onclick: async () => { try { await navigator.clipboard.writeText(code); said.textContent = 'Copied.'; } catch { box.select(); said.textContent = 'Select the code and copy it.'; } } }), ' ',
        el('button', { className: 'text-button', type: 'button', textContent: 'Save it as a file', onclick: () => { const u = URL.createObjectURL(new Blob([`Your Nexus feedback code\n\n${code}\n\nUse it at ${location.origin}/feedback to see the answer or delete the report. Keep it to yourself.\n`], { type: 'text/plain' })), a = el('a', { href: u, download: 'nexus-feedback-code.txt' }); a.click(); setTimeout(() => URL.revokeObjectURL(u), 1000); said.textContent = 'Saved to your downloads.'; } })), said);
  }
  const back = $('[data-back]');
  if (back) {
    const code = $('#code'), say = $('[data-say=back]'), gone = $('[data-gone]', back), STATE = { new: 'It arrived. No answer yet.', seen: 'I’ve seen it. No answer yet.', planned: 'It’s planned.', doing: 'I’m working on it.', done: 'It’s done.', declined: 'I’m not going to do this one.' };
    const go = async (method) => {
      const m = /([a-f0-9]{32})\.([A-Za-z0-9_-]{43})(?![A-Za-z0-9_-])/.exec(code.value.replace(/\s+/g, '')); if (!m) { say.textContent = 'That’s not a whole code. Copy all of it.'; code.focus(); return; }
      if (method === 'DELETE' && !confirm('Delete this report? You can’t undo this.')) return; for (const b of back.querySelectorAll('button')) b.disabled = true; say.textContent = 'One moment…';
      try {
        const r = await fetch(`${at}feedback/${m[1]}`, { method, headers: { authorization: 'Receipt ' + m[2] }, credentials: 'omit', referrerPolicy: 'no-referrer', cache: 'no-store', signal: AbortSignal.timeout(20000) }).catch(() => { throw new Error(AWAY()); }), v = await r.json().catch(() => null);
        if (r.status === 404 && v && v.error) say.textContent = 'There’s no report with that code. It might be deleted already.'; else if (!r.ok || !v) throw new Error((v && v.error && v.error.message) || AWAY());
        else if (method === 'DELETE') { code.value = ''; say.textContent = 'It’s deleted.'; } else say.replaceChildren(STATE[v.status] || 'It arrived.', ...(v.reply ? [el('br'), el('b', {}, 'My answer: '), v.reply] : []));
      } catch (e) { say.textContent = e.message; } finally { for (const b of back.querySelectorAll('button')) b.disabled = false; }
    };
    back.onsubmit = (e) => { e.preventDefault(); go('GET'); }; gone.onclick = () => go('DELETE');
  }
  const beta = $('[data-beta]');
  if (beta) ask('beta').then(({ latest: r }) => {
    const say = $('[data-say=beta]'), put = (k, l, none) => $(`[data-${k}]`).replaceChildren(...(l.length ? l : [none]).map((x) => el('li', {}, x)));
    if (!r) { say.textContent = 'There’s no beta right now. When there is one, it’ll be here.'; return; }
    if (!/^https:\/\/drive\.google\.com\//.test(r.url)) throw new Error('The download link is wrong right now. Try again later.');
    $('[data-version]').textContent = 'Nexus ' + r.version + ' beta'; $('[data-day]').textContent = ['Released ' + day(r.day), r.build && 'build ' + r.build].filter(Boolean).join(', '); $('[data-get]').href = r.url;
    put('notes', r.notes, ''); put('issues', r.issues, 'None that I know of.'); say.hidden = true; $('[data-release]').hidden = false;
  }).catch((e) => { $('[data-say=beta]').textContent = e.message; });
  const state = $('[data-list=status]');
  if (state) ask('status').then((r) => {
    const names = { accounts: 'New accounts', sync: 'Sharing between devices', publishing: 'Publishing to the community', feedback: 'Feedback' }, off = Object.keys(names).filter((k) => r.open[k] === false); $('[data-say=status]').textContent = off.length ? 'Some of it is switched off at the moment.' : 'Everything is working.';
    state.replaceChildren(...Object.entries(names).flatMap(([k, n]) => [el('dt', {}, n), el('dd', {}, r.open[k] === false ? 'Off' : 'Working')])); $('[data-list=notices]').replaceChildren(...r.notices.map((n) => el('li', {}, el('b', {}, n.title), ' ', n.text)));
  }).catch(() => { $('[data-say=status]').textContent = 'The service does not answer at the moment. Nexus itself keeps working.'; });
})();
