// The pages that ask the Nexus service something: community, feedback, status. No cookies, nothing kept, and everything that comes back is put in as text.
(() => {
  'use strict';
  const at = document.querySelector('meta[name=nexus-service]').content + '/v1/', $ = (s, r = document) => r.querySelector(s), COLOR = /^#[0-9a-f]{6}$/i;
  const el = (tag, props = {}, ...kids) => { const e = document.createElement(tag); for (const [k, v] of Object.entries(props)) k in e ? (e[k] = v) : e.setAttribute(k, v); e.append(...kids.filter((k) => k !== null && k !== '')); return e; };
  async function ask(path, body) {
    let r; try { r = await fetch(at + path, { method: body ? 'POST' : 'GET', headers: body ? { 'content-type': 'application/json' } : {}, body: body && JSON.stringify(body), credentials: 'omit', referrerPolicy: 'no-referrer', signal: AbortSignal.timeout(20000) }); } catch { throw new Error('The Nexus service could not be reached. Try again in a while.'); }
    const v = await r.json().catch(() => null); if (r.ok && v) return v; throw new Error((v && v.error && v.error.message) || 'The Nexus service is busy. Try again in a while.');
  }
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
    const say = $('[data-say=feedback]'), pics = [], shelf = $('[data-pics]'), file = $('#pics'), hex = [...crypto.getRandomValues(new Uint8Array(16))].map((x) => x.toString(16).padStart(2, '0')).join('');
    // Drawn anew and made smaller: where and with what a picture was taken does not come along.
    const shrink = async (f) => { const b = await createImageBitmap(f).catch(() => { throw new Error('That is not a picture this page can read.'); }), c = el('canvas'); for (let side = 1800; side > 500; side *= .75) { const k = Math.min(1, side / Math.max(b.width, b.height)); c.width = Math.round(b.width * k); c.height = Math.round(b.height * k); c.getContext('2d').drawImage(b, 0, 0, c.width, c.height); const u = c.toDataURL('image/jpeg', .85); if (u.length < 1_900_000) return { u, w: c.width, h: c.height, blob: await new Promise((ok) => c.toBlob(ok, 'image/jpeg', .85)) }; } throw new Error('That picture is too large.'); };
    const show = () => shelf.replaceChildren(...pics.map((p, i) => { const img = el('img', { src: URL.createObjectURL(p.blob), alt: 'Picture ' + (i + 1), width: p.w, height: p.h }); return el('li', {}, img, el('button', { type: 'button', className: 'text-button', textContent: 'Remove', onclick: () => { pics.splice(i, 1); show(); } })); }));
    file.onchange = async () => { say.textContent = ''; for (const f of file.files) { if (pics.length >= 3) { say.textContent = 'Three pictures at most.'; break; } try { pics.push(await shrink(f)); } catch (e) { say.textContent = e.message; } } file.value = ''; show(); };
    const key = document.documentElement.dataset.person; let check = ''; if (key) addEventListener('load', () => { if (globalThis.turnstile) turnstile.render('[data-person]', { sitekey: key, callback: (t) => { check = t; }, 'expired-callback': () => { check = ''; } }); });
    form.onsubmit = async (e) => {
      e.preventDefault(); const text = $('#text').value.trim(), send = $('button.button', form); if (text.length < 5) { say.textContent = 'Write a few words first.'; $('#text').focus(); return; } if (key && !check) { say.textContent = 'Wait for the check above the button, then press Send again.'; return; }
      send.disabled = true; say.textContent = 'Sending…';
      try { await ask('feedback', { id: hex, product: 'website', kind: form.elements.kind.value, text, contact: $('#contact').value.trim(), pictures: pics.map((p) => p.u), check }); form.replaceChildren(el('p', { className: 'lead', role: 'status', tabIndex: -1 }, 'Sent. Thank you.')); form.firstChild.focus(); }
      catch (er) { say.textContent = er.message; send.disabled = false; if (key && globalThis.turnstile) { check = ''; turnstile.reset(); } }
    };
  }
  const state = $('[data-list=status]');
  if (state) ask('status').then((r) => {
    const names = { accounts: 'New accounts', sync: 'Sharing between devices', publishing: 'Publishing to the community', feedback: 'Feedback' }, off = Object.keys(names).filter((k) => r.open[k] === false); $('[data-say=status]').textContent = off.length ? 'Some of it is switched off at the moment.' : 'Everything is working.';
    state.replaceChildren(...Object.entries(names).flatMap(([k, n]) => [el('dt', {}, n), el('dd', {}, r.open[k] === false ? 'Off' : 'Working')])); $('[data-list=notices]').replaceChildren(...r.notices.map((n) => el('li', {}, el('b', {}, n.title), ' ', n.text)));
  }).catch(() => { $('[data-say=status]').textContent = 'The service does not answer at the moment. Nexus itself keeps working.'; });
})();
