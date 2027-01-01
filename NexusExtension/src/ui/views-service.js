// What Nexus offers over the network, all of it optional: your other devices and the account behind them, feedback, and themes and school days that
// others published. Only feedback is open (core/service.js); the rest is not drawn until the service has an address. Nothing is sent before a button says so.
(function (root) {
  'use strict';
  const U = root.NexusUtil, days = (iso) => (iso ? new Date(iso + 'T12:00:00').toLocaleDateString([], { month: 'short', day: 'numeric' }) : ''), when = (at) => new Date(at).toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
  const ask = (ctx, type, m) => ctx.act.service(type, m).then((r) => r || { ok: false, error: 'Nexus was just updated. Reload this page and try again.' });
  /** A box over the page: { el, body, close }. Escape and the dark around it close it; the keyboard stays inside. */
  function box(ctx, k, title, small) {
    const { h, btn } = k, was = (ctx.act.host().getRootNode() || ctx.doc).activeElement, body = h('div', { class: 'stack' }), close = () => { el.remove(); if (was && was.focus) was.focus(); };
    const m = h('div', { class: 'modal svc' + (small ? ' small1' : ''), role: 'dialog', 'aria-modal': 'true', 'aria-label': title }, h('div', { class: 'row between' }, h('h2', {}, title), btn('×', close, { kind: 'quiet icon', aria: 'Close' })), body), el = h('div', { class: 'modalback over', on: { mousedown: (e) => { if (e.target === el) close(); }, keydown: (e) => {
      if (e.key === 'Escape') { e.stopPropagation(); close(); } if (e.key !== 'Tab') return; const all = [...m.querySelectorAll('button,input,select,textarea,a[href]')].filter((x) => !x.disabled && x.offsetParent), at = all.indexOf((el.getRootNode() || ctx.doc).activeElement), to = e.shiftKey ? (at <= 0 ? all.length - 1 : -1) : at === all.length - 1 ? 0 : -1; if (to >= 0) { e.preventDefault(); all[to].focus(); } } } }, m);
    for (const o of ctx.act.host().querySelectorAll(':scope>.modalback.over')) o.remove();        // one at a time
    ctx.act.host().append(el); return { el, body, close, ready: () => { const f = m.querySelector('textarea,input,select,.btn.primary'); if (f) f.focus(); } };
  }
  /** A pane that asks the service is made once for each visit: the screens are drawn anew at every change, and that must not ask again. */
  const once = (ctx, name, make) => { const was = ctx.ui['svc-' + name]; if (was && was.isConnected) { if (was.__again) was.__again(ctx); return was; } return (ctx.ui['svc-' + name] = make()); };
  const random = (n) => crypto.getRandomValues(new Uint8Array(n));
  const busy = async (b, work) => { b.disabled = true; try { return await work(); } finally { b.disabled = false; } };

  /** What everybody should know now, such as sync being slow for an hour. Empty nearly always. */
  function notices(ctx, k) {
    const at = k.h('div', { class: 'stack', role: 'status', hidden: true }); ask(ctx, 'nxFeedback', { action: 'notices' }).then((r) => { const l = (r && r.items) || []; at.hidden = !l.length; U.setChildren(at, l.map((n) => k.h('p', { class: 'notice small' }, k.h('b', {}, n.title), n.text ? ' ' + n.text : ''))); }); return at;
  }

  // ---------- your devices
  /** A code to keep. It is shown once: Nexus does not have it afterwards. */
  function codeBox(ctx, k, code, done) {
    const { h, btn } = k, said = h('p', { class: 'small muted', role: 'status' }), ok = h('input', { type: 'checkbox', on: { change: () => { go.disabled = !ok.checked; } } }), go = btn('Done', done, { kind: 'primary' }); go.disabled = true;
    return h('div', { class: 'stack' }, h('p', { class: 'small' }, 'You need this code if you lose all your devices. We don’t have it and can’t send it to you again, so keep it somewhere safe.'), h('p', { class: 'bigcode', tabindex: '0', 'aria-label': 'Recovery code' }, code),
      h('div', { class: 'row' }, btn('Copy', async () => { try { await ctx.doc.defaultView.navigator.clipboard.writeText(code); said.textContent = 'Copied.'; } catch (_) { said.textContent = 'Select the code and copy it.'; } }), btn('Save as a file', () => { const a = ctx.doc.createElement('a'); a.href = URL.createObjectURL(new Blob(['Nexus recovery code\n\n' + code + '\n\nIt gets your Nexus things back if you lose all your devices. Keep it to yourself.\n'], { type: 'text/plain' })); a.download = 'nexus-recovery-code.txt'; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 9000); said.textContent = 'Saved to your downloads.'; })), said,
      h('label', { class: 'check' }, ok, h('span', {}, 'I have kept this code')), h('div', { class: 'row' }, go));
  }
  /** Asks for the recovery code. `work` is tried with it and answers what the service said; `done` gets that, or null. */
  function askCode(ctx, k, why, work, done) {
    const { h, btn, field } = k, b = box(ctx, k, 'Enter your recovery code', true), code = h('textarea', { rows: 2, spellcheck: 'false', autocomplete: 'off', autocapitalize: 'characters', class: 'linkcode', 'aria-label': 'Recovery code' }), say = h('p', { class: 'small', role: 'status' }), end = (r) => { code.value = ''; done(r); done = () => {}; };
    const go = btn('Continue', () => busy(go, async () => { if (!code.value.trim()) { code.focus(); return; } say.textContent = ''; const r = await work(code.value.trim()); if (!r.ok) { say.textContent = r.error; return; } end(r); b.close(); }), { kind: 'primary' });
    b.body.append(h('p', { class: 'small' }, why), field('Recovery code', code), h('p', { class: 'small muted' }, 'Lost it? Leave the account here and make a new one. Everything in this browser stays.'), say, h('div', { class: 'row' }, go, btn('Cancel', b.close, { kind: 'quiet' })));
    const gone = setInterval(() => { if (!b.el.isConnected) { clearInterval(gone); end(null); } }, 400); b.ready();
  }
  const devices = (ctx, k) => once(ctx, 'devices', () => devicesPane(ctx, k)), sent = (ctx, k) => once(ctx, 'sent', () => sentCard(ctx, k)), published = (ctx, k) => once(ctx, 'published', () => publishedCard(ctx, k));
  function devicesPane(ctx, k) {
    const { h, btn, field } = k, pane = h('div', { class: 'stack' }), say = h('p', { class: 'small', role: 'status' }), line = h('p', { role: 'status' }); let s = null, look = null;
    const told = (st) => { line.className = ['offline', 'attention', 'newer', 'full'].includes(st.state) ? 'notice small' : 'small'; line.textContent = !s.scope ? 'Open Schoology while signed in, so Nexus knows whose work this is.' : !s.here ? 'You are signed in to a different Schoology account now. It is not part of this Nexus account.' : st.state === 'ok' ? `Up to date. ${when(st.at)}.` : st.state === 'newer' ? 'Another device has a newer Nexus. Update this one.' : st.state === 'full' ? 'Your account is full, so some pictures stay on this browser.' : st.why || 'Getting ready…'; };
    pane.__again = async (c) => { ctx = c; if (look && look.isConnected) { const n = looks(c, k); look.replaceWith(n); look = n; } const was = s, now = await go('status'); if (!was || !now.ok) return; s = now; if (was.signedIn !== now.signedIn || was.open !== now.open || was.here !== now.here) draw(); else if (now.signedIn) told(now.state || {}); };
    const run = (label, work, kind) => { const b = btn(label, () => busy(b, async () => { say.textContent = ''; const r = await work(); if (r && !r.ok && r.error) say.textContent = r.error; }), { kind }); return b; }, go = (action, more) => ask(ctx, 'nxAccount', { action, ...more });
    /** What could shut you out, or let somebody else in, asks for the recovery code. Cancelled, nothing happens. */
    const sure = async (action, more, why) => { const r = await go(action, more); return r.code === 'prove' ? new Promise((done) => askCode(ctx, k, why, (code) => go(action, { ...more, code }), done)) : r; };
    if (ctx.env === 'page') return h('div', { class: 'card stack' }, h('h2', {}, 'Your devices'), h('p', { class: 'small' }, 'Set this up on Nexus’s own page.'), h('div', { class: 'row' }, btn('Open Nexus', () => ctx.act.openPage('app/app.html#settings?' + encodeURIComponent(JSON.stringify({ tab: 'devices' }))), { kind: 'primary' })));
    const draw = async () => {
      s = await go('status'); if (!s.ok || (!s.open && !s.drive && !s.signedIn)) { U.setChildren(pane, U.kids([h('div', { class: 'card stack' }, h('h2', {}, 'Your devices'), h('p', { class: 'small' }, 'Nexus accounts are not open yet. Until then, Nexus Desk keeps this browser and your other devices the same.'))])); return; }
      const st = s.state || {}; if (!s.signedIn && ['removed', 'erased'].includes(st.state)) say.textContent = st.state === 'erased' ? 'Syncing was deleted for all your devices on another one. Everything in this browser stayed.' : 'This browser was removed from your devices on another one. Everything in it stayed.';
      U.setChildren(pane, U.kids([notices(ctx, k), ...(s.signedIn ? (s.kind === 'drive' ? D.inside(st) : inside(st)) : s.drive ? ways() : outside())]));
    };
    // Three ways, each as good as the others. What differs is where the sealed copy is.
    let way = ''; const ways = () => {
      if (!way) way = s.google ? 'drive' : 'here'; const one = (id, name, text) => h('label', { class: 'check' }, h('input', { type: 'radio', name: 'nxway', checked: way === id, on: { change: () => { way = id; say.textContent = ''; draw(); } } }), h('span', {}, h('b', {}, name), h('br'), h('span', { class: 'small muted' }, text)));
      return [h('div', { class: 'card stack', role: 'radiogroup', 'aria-label': 'How do you want to sync?' }, h('h2', {}, 'How do you want to sync?'), one('here', 'Only this browser', 'Nothing is sent anywhere. Everything works the same.'), one('drive', 'Google Drive', 'Your devices sync through a hidden folder in your own Google Drive.'), s.open ? one('cloud', 'Nexus Cloud', 'Your devices sync through our server. You don’t need an email or a password.') : null,
        h('p', { class: 'small muted' }, 'Whichever you pick, only your devices can read it, and you can change it later without losing anything.'), way === 'here' ? say : null), ...(way === 'drive' ? D.outside() : way === 'cloud' ? outside() : [])];
    };
    const D = driveParts({ k, pane, say, line, run, told, draw: () => draw(), state: () => s, go, ctx: () => ctx, looks: () => (look = looks(ctx, k)) });
    const outside = () => {
      const code = h('textarea', { rows: 3, spellcheck: 'false', autocomplete: 'off', placeholder: 'NEXUS-LINK:… or your recovery code' });
      return [h('div', { class: 'card stack' }, h('h2', {}, 'The same Nexus everywhere'), h('p', { class: 'small' }, 'An account keeps your tasks, done marks, events, schedule, course looks and themes the same on all your devices. It has no name, email or password. What you share is sealed on your device first: the service carries it and cannot read it.'),
        h('p', { class: 'small muted' }, 'Nexus works the same without one. Your Schoology sign-in is never part of it, and grades only if you say so.'),
        h('div', { class: 'row' }, run('Make an account', async () => { const r = await go('make'); if (r.ok) { const b = box(ctx, k, 'Your recovery code', true); b.body.append(codeBox(ctx, k, r.code, () => { b.close(); draw(); })); await draw(); } return r; }, 'primary'))),
      h('div', { class: 'card stack' }, h('h2', {}, 'You have one already?'), field('Code', code, 'From your own other device under “Add a device”, or your recovery code. Never use one somebody sent you.'), h('div', { class: 'row' }, run('Use this code', async () => { const t = code.value.trim(); if (!t) { code.focus(); return null; } const r = await go(/NEXUS-LINK/.test(t.toUpperCase()) ? 'join' : 'recover', { text: t }); if (r.ok) await draw(); return r; })), say)];
    };
    const inside = (st) => {
      const list = h('ul', { class: 'list' }, h('li', { class: 'small muted' }, 'Looking…')), room = h('p', { class: 'small muted' });
      go('show').then((r) => { if (r.removed) return draw(); if (!r.ok) { U.setChildren(list, [h('li', { class: 'small muted' }, r.error)]); return; } room.textContent = `${Math.max(0.1, r.bytes / 1e6).toFixed(1)} MB of ${Math.round(r.limit / 1e6)} MB used.`;
        U.setChildren(list, r.devices.map((d) => h('li', { class: 'row between' }, h('span', {}, h('b', {}, d.name), h('span', { class: 'small muted' }, d.me ? ' This browser' : ' Last here ' + days(d.seen))), d.me ? run('Rename', async () => { const name = (await ctx.act.ask('A name for this browser', d.name) || '').trim(); if (!name) return null; const x = await go('rename', { text: name }); await draw(); return x; }, 'quiet') : run('Remove', async () => { if (!await ctx.act.confirm(`Take ${d.name} off your account? It gets nothing new from then on. What it already has stays on it. If it was stolen, use Change the keys instead.`)) return null; const x = await sure('drop', { id: d.id }, `To take ${d.name} off your account.`); await draw(); return x; }, 'quiet')))); });
      told(st); look = looks(ctx, k);
      return [h('div', { class: 'card stack' }, h('h2', {}, 'Your devices'), line, list,
        h('div', { class: 'row' }, run('Add a device', async () => { const r = await sure('link', {}, 'To let another device in.'); if (r && r.ok) linkBox(r); return r; }, 'primary'), s.scope && !s.here ? run('Add this Schoology account', async () => { const r = await go('here'); await draw(); return r; }) : run('Sync now', async () => { const r = await go('now'); await draw(); return r; })), say),
      h('div', { class: 'card stack' }, h('h2', {}, 'What is shared'), h('p', { class: 'small' }, 'Tasks, done marks, stars, events, school schedule, course names, colors and covers, and themes.'),
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.grades, on: { change: async (e) => { const r = await go('grades', { on: e.target.checked }); if (!r.ok && r.error) say.textContent = r.error; } } }), h('span', {}, 'Also my grades and their recorded history. Turn it off and your other devices erase what this browser gave them.')),
        look, room),
      h('div', { class: 'card stack' }, h('h2', {}, 'Account'), h('div', { class: 'row' }, run('New recovery code', async () => { if (!await ctx.act.confirm('Make a new recovery code? The one you have now stops working.')) return null; const r = await sure('renew', {}, 'The one you have now, to replace it.'); if (r && r.ok) { const b = box(ctx, k, 'Your new recovery code', true); if (r.unsure) b.body.append(h('p', { class: 'notice small' }, 'The service did not answer. Keep the old code as well until you have made another.')); b.body.append(codeBox(ctx, k, r.code, b.close)); } return r; }),
        run('Change the keys', async () => { if (!await ctx.act.confirm('Change the keys of your account? For a lost or stolen device: every other device is signed out, and what it knows opens nothing new. You add your devices again afterwards. Nothing on them is lost, and your recovery code stays the same.')) return null; const r = await sure('keys', {}, 'To change the keys.'); await draw(); return r; }),
        run('Leave on this browser', async () => { if (!await ctx.act.confirm('Stop sharing on this browser? Everything in it stays. Your other devices go on.')) return null; const r = await go('leave'); await draw(); return r; }, 'quiet'),
        run('Delete the account', async () => { if (!await ctx.act.confirm('Delete your Nexus account? The sealed copy and everything you published are deleted. What is on your devices stays on them. This cannot be undone.')) return null; const r = await sure('erase', {}, 'To delete the account.'); await draw(); return r; }, 'danger')))];
    };
    const linkBox = (r) => { const b = box(ctx, k, 'Add a device', true), left = h('p', { class: 'small muted', role: 'status' }), t = h('textarea', { class: 'linkcode', rows: 5, readonly: true, 'aria-label': 'Code for one device' }); t.value = r.text; const tick = () => { if (!b.el.isConnected) return; const n = Math.max(0, Math.round((r.ends - Date.now()) / 60000)); left.textContent = r.ends > Date.now() ? `Works once, for ${Math.max(1, n)} more minute${n > 1 ? 's' : ''}.` : 'This code has expired. Close this and make another.'; setTimeout(tick, 15000); };
      b.body.append(h('p', { class: 'small' }, 'On the other device open Settings, then Devices, and paste this code. Whoever has it can read what your devices share. Give it to nobody, and never use a code that somebody else sent you.'), t, h('div', { class: 'row' }, btn('Copy', async () => { t.select(); try { await ctx.doc.defaultView.navigator.clipboard.writeText(r.text); left.textContent = 'Copied.'; } catch (_) { /* it is selected */ } }, { kind: 'primary' })), left); tick(); b.ready(); };
    draw(); return pane;
  }
  /** Syncing through the student's own Google Drive (docs/device-ring.md): what the pane above shows for it. */
  function driveParts({ k, pane, say, line, run, told, draw, state, go, ctx, looks }) {
    const { h, btn, field } = k, ring = (action, more) => ask(ctx(), 'nxRing', { action, ...more }); let stage = '', turn = 0, showing = '';
    /** One thing is watched at a time, and only while it is on the screen. */
    const watch = (every, look) => { const mine = ++turn; const next = async () => { if (mine !== turn || !pane.isConnected) return; if (!ctx().doc.hidden && await look() === false) return; setTimeout(next, every); }; setTimeout(next, every); };
    const keep = (code, title) => { if (showing === code) return; showing = code; const b = box(ctx(), k, title, true); b.body.append(codeBox(ctx(), k, code, async () => { b.close(); showing = ''; await ring('kept'); draw(); })); b.ready(); };
    // Chrome asks the student itself, and only answers a click: so this comes before anything else.
    const google = (other = false) => run(other ? 'Use another Google account' : 'Sign in with Google', async () => {
      if (!await ctx().act.requestPermission('identity')) return { ok: false, error: 'Chrome has to let Nexus open Google’s sign-in page. Press it again and choose Allow.' };
      const r = await ring('google', { other }); if (r.ok && r.moveTo) {
        const to = r.moveTo; if (!await ctx().act.confirm(`Move your devices to ${to}? Everything they keep goes there, and the copy in ${state().google.trim() || 'the old account'} is deleted. Your other devices ask you to sign in to it once. Your recovery code stays the same.`)) { await ring('stay'); return null; }
        const m = await ring('move'); await draw(); if (m.ok) say.textContent = m.all ? `Your devices sync through ${to} now. Sign in to it on the others too.` : `This browser syncs through ${to} now. Sign in to it on your others, and they bring what they have.`; return m.ok ? null : m;
      }
      if (!r.ok || state().signedIn) { if (r.ok) await draw(); return r; } if (r.there) { stage = 'join'; await draw(); return r; }
      const m = await ring('make'); await draw(); if (m.ok && m.code) keep(m.code, 'Your recovery code'); return m; }, other ? 'quiet' : 'primary');
    const outside = () => {
      const s = state(); turn++; if (!s.google) return [h('div', { class: 'card stack' }, h('h2', {}, 'Google Drive'), h('p', { class: 'small' }, 'Nexus only gets a hidden folder of its own. It can’t see your files, and Google can’t read what’s in it. Use a personal Google account you’ll keep, because schools often block this. If a parent manages your account, they might have to approve it.'), h('div', { class: 'row' }, google()), say)];
      const back = run('Cancel', async () => { stage = ''; turn++; const r = await ring('back'); await draw(); return r; }, 'quiet'), at = h('div', { class: 'stack', role: 'status', 'aria-live': 'polite' }), card = h('div', { class: 'card stack' }, h('h2', {}, 'You already sync through this Google Drive'), at);
      if (stage === 'code') {
        const code = h('textarea', { rows: 2, spellcheck: 'false', autocomplete: 'off', class: 'linkcode' });
        U.setChildren(at, [field('Recovery code', code), h('div', { class: 'row' }, run('Use this code', async () => { const t = code.value.trim(); if (!t) { code.focus(); return null; } const r = await ring('recover', { text: t }); if (r.ok) { stage = ''; await draw(); } return r; }, 'primary'), btn('Back', () => { stage = 'join'; say.textContent = ''; draw(); }))]);
        card.append(say, h('div', { class: 'row' }, run('I don’t have the code either', async () => { if (!await ctx().act.confirm('Delete what’s in your Google Drive and start over with this browser? Do this only if you don’t have your other devices or the code any more. This can’t be undone.')) return null; const c = await ring('clear'); if (!c.ok) return c; const m = await ring('make'); stage = ''; await draw(); if (m.ok && m.code) keep(m.code, 'Your recovery code'); return m; }, 'danger'), back)); return [card];
      }
      let agreed = '', last = ''; const number = (n) => h('p', { class: 'bigcode digits', 'aria-label': n.replace(/\D/g, '').split('').join(' ') }, n);
      const show = (r) => {
        const now = JSON.stringify([r.step, r.numbers, agreed]); if (now === last) return; last = now; const stop = async () => { turn++; await ring('stop'); show({ step: 'refused' }); };
        U.setChildren(at, r.step === 'compare' || r.step === 'agreed' ? [h('p', {}, r.step === 'agreed' || agreed ? 'Now press Yes on your other device. It has to show this number.' : 'Press Yes here if your other device shows the same number, and then there too.'),
          ...r.numbers.flatMap((n) => [r.numbers.length > 1 ? h('p', { class: 'small' }, n.with) : null, number(n.digits), r.step === 'agreed' || agreed === n.digits ? null : h('div', { class: 'row' }, btn('Yes, it’s the same', async () => { agreed = n.digits; await ring('agree', { text: n.digits }); show(r); }, { kind: 'primary' }), btn('It’s different', stop, { kind: 'quiet' }))])]
          : r.step === 'waiting' ? [h('p', {}, 'Open Nexus on a device you already use. It asks you there if this is you.')] : [h('p', {}, r.step === 'over' ? 'That took too long.' : 'This browser was not let in.'), h('div', { class: 'row' }, btn('Try again', join, { kind: 'primary' }))]);
      };
      const join = async () => { agreed = ''; say.textContent = ''; const r = await ring('join'); if (!r.ok) { say.textContent = r.error; show({ step: 'refused' }); return; } if (r.joined) { stage = ''; await draw(); return; } show(r); watch(2000, async () => { const x = await ring('look'); if (!x.ok) { say.textContent = x.error; return true; } say.textContent = ''; if (x.joined) { stage = ''; await draw(); return false; } show(x); return !['refused', 'over', 'elsewhere'].includes(x.step); }); };
      card.append(say, h('div', { class: 'row' }, btn('I don’t have another device', async () => { turn++; stage = 'code'; await ring('stop'); draw(); }), back)); join(); return [card];
    };
    const which = (s) => {
      const days = h('b', {}, 'Off'), row = (a, b) => h('li', { class: 'row between' }, h('span', {}, a), b); ask(ctx(), 'nxDays', { action: 'status' }).then((r) => { if (r.ok && r.on) days.textContent = r.email || 'On'; });
      return h('ul', { class: 'list' }, row('This browser syncs with', h('b', {}, s.google.trim() || 'Google Drive')), row('Schoology', h('b', {}, s.school || 'Not connected')), row('Google Calendar', days));
    };
    const inside = (st) => {
      const s = state(), c = ctx(), list = h('ul', { class: 'list' }, h('li', { class: 'small muted' }, 'Looking…')), trouble = ['google', 'school'].includes(st.code) || st.state === 'moved', empty = st.state === 'emptied'; let many = 0;
      const fill = () => ring('show').then((r) => { many = r.ok ? r.devices.length : 0; if (r.code) keep(r.code, 'Your new recovery code'); U.setChildren(list, r.ok ? r.devices.map((d) => h('li', { class: 'row between' }, h('span', {}, h('b', {}, d.name || 'A device'), h('span', { class: 'small muted' }, d.me ? ' This browser' : d.seen ? ' Last here ' + days(d.seen) : '')), d.me ? run('Rename', async () => { const name = (await c.act.ask('A name for this browser', d.name) || '').trim(); if (!name) return null; const x = await ring('rename', { text: name }); await fill(); return x; }, 'quiet')
        : run('Remove', async () => { if (!await c.act.confirm(`Remove ${d.name}? It gets nothing new from then on, and your other devices keep working. What it already has stays on it. You get a new recovery code, because it might know the old one. If you lost it, also sign it out of your Google account.`)) return null; const x = await ring('remove', { id: d.id }); await draw(); if (x.code) keep(x.code, 'Your new recovery code'); return x; }, 'quiet'))) : [h('li', { class: 'small muted' }, r.error)]); });
      if (!trouble && !empty) { fill(); watch(6000, async () => { const r = await ring('members'); if (r.ok) { if (many && many !== r.members) await fill(); many = r.members; } return true; }); } else U.setChildren(list, []);
      told(st); if (empty) { line.className = 'notice small'; line.textContent = 'Nexus’s folder in your Google Drive is empty. Everything is still in this browser.'; } if (st.state === 'moved') { line.className = 'notice small'; line.textContent = `Your devices sync through ${st.to || 'another Google account'} now. Sign in to it here too. Everything is still in this browser.`; }
      const came = (st.joined || []).map((x) => x.name).filter(Boolean), heard = [...(came.length ? [`${came.join(', ')} can now sync with your devices.`] : []), ...(st.told || [])], news = heard.length ? h('div', { class: 'row between' }, h('span', { class: 'small' }, heard.join(' ')), run('OK', async () => { const r = await ring('seen'); news.remove(); return r; }, 'quiet')) : null;
      return [h('div', { class: 'card stack' }, h('h2', {}, 'Your devices'), line, news, list, h('div', { class: 'row' }, trouble ? google() : empty ? run('Put it back', async () => { const r = await ring('restore'); await draw(); return r; }, 'primary') : s.scope && !s.here ? run('Add this Schoology account', async () => { const r = await go('here'); await draw(); return r; }, 'primary') : run('Sync now', async () => { const r = await go('now'); await draw(); return r; })), say, h('p', { class: 'small muted' }, `To add one, open Nexus on it, choose Google Drive and sign in to ${s.google.trim() || 'the same Google account'}. This browser asks you then if it’s you.`)),
        h('div', { class: 'card stack' }, h('h2', {}, 'What is shared'), h('p', { class: 'small' }, 'Tasks, done marks, stars, events, school schedule, course names, colors and covers, and themes.'), h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.grades, on: { change: async (e) => { const r = await go('grades', { on: e.target.checked }); if (!r.ok && r.error) say.textContent = r.error; } } }), h('span', {}, 'Also my grades and their recorded history. Turn it off and your other devices erase what this browser gave them.')), looks()),
        h('div', { class: 'card stack' }, h('h2', {}, 'Which account is which'), which(s), h('p', { class: 'small muted' }, 'Your devices all have to use the same Google account to sync. Schoology and your calendar can be different ones.')),
        h('div', { class: 'card stack' }, h('h2', {}, 'Google Drive'), h('div', { class: 'row' }, google(true), run('New recovery code', async () => { if (!await c.act.confirm('Make a new recovery code? The one you have now stops working.')) return null; const r = await ring('code'); if (r.ok) keep(r.code, 'Your new recovery code'); return r; }),
          run('Stop on this browser', async () => { if (!await c.act.confirm('Stop syncing on this browser? Everything here stays, and your other devices keep syncing.')) return null; const r = await ring('leave'); await draw(); return r; }, 'quiet'),
          run('Delete it from Google Drive', async () => { if (!await c.act.confirm('Delete syncing for all your devices? This deletes the copy in your Google Drive. Everything already on your devices stays there.')) return null; const r = await ring('erase'); await draw(); return r; }, 'danger')))];
    };
    return { outside, inside };
  }
  /** Whether this browser wears what the others wear. The same two answers as with Nexus Desk. */
  function looks(ctx, k) {
    const { h } = k, one = (what, text) => h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: ctx.settings.share[what] !== false, on: { change: async (e) => { const on = e.target.checked; let r = await ctx.act.share(what, on, 'ask'); if (on && r.differs) r = await ctx.act.share(what, true, await ctx.act.confirm('This browser looks different from your other devices. OK uses theirs here. Cancel uses this one everywhere.') ? 'take' : 'give'); if (!r.ok) e.target.checked = !on; } } }), h('span', {}, text));
    return h('div', { class: 'stack', style: { gap: '6px' } }, one('theme', 'The same theme on every device'), one('art', 'The same course covers on every device'));
  }

  // ---------- feedback
  const KINDS = [['bug', 'Something is wrong'], ['feature', 'An idea'], ['general', 'Something else']], STATE = { new: 'Sent', seen: 'Read', planned: 'Planned', doing: 'Being worked on', done: 'Done', declined: 'Not planned', gone: 'Deleted' };
  const ASK = { bug: 'What happened, and what did you expect?', feature: 'What would you like Nexus to do?', general: 'What would you like to say?' };
  const AREAS = [['', 'Not sure'], ['home', 'Home'], ['assignments', 'Assignments'], ['calendar', 'Calendar'], ['courses', 'Courses'], ['grades', 'Grades'], ['schedule', 'School schedule'], ['search', 'Search'], ['notes', 'Notes and bookmarks'], ['studio', 'Themes and Studio'], ['settings', 'Settings'], ['schoology', 'Schoology’s own pages'], ['install', 'Installing or updating'], ['other', 'Something else']];
  const PART = { home: 'home', assignments: 'assignments', calendar: 'calendar', courses: 'courses', search: 'search', library: 'notes', grades: 'grades' };
  /** Which browser and system, as exactly as the browser itself says it: { platform, browser }. */
  async function machine(ctx) {
    const n = ctx.doc.defaultView.navigator || {}, d = n.userAgentData, brand = (l) => (l || []).find((x) => /Edge|Brave|Opera|Vivaldi/.test(x.brand)) || (l || []).find((x) => x.brand === 'Google Chrome') || (l || []).find((x) => x.brand === 'Chromium');
    const more = d && d.getHighEntropyValues ? await d.getHighEntropyValues(['platformVersion', 'fullVersionList']).catch(() => ({})) : {}, b = brand(more.fullVersionList) || brand(d && d.brands), os = (d && d.platform) || '', v = String(more.platformVersion || ''), major = parseInt(v, 10);
    return { platform: [os, os === 'Windows' ? (major >= 13 ? '11' : major ? '10' : '') : v.replace(/(\.0)+$/, '')].filter(Boolean).join(' '), browser: b ? `${b.brand.replace('Google ', '').replace('Microsoft ', '')} ${parseInt(b.version, 10)}` : 'Chrome ' + ((/Chrome\/(\d+)/.exec(n.userAgent || '') || [])[1] || '') };
  }
  /** Sent only if the student ticks it. No address, name, course, grade or account number is ever in it. */
  function details(ctx) {
    const w = ctx.doc.defaultView, n = w.navigator || {}, t = root.NexusThemes.builtin(ctx.settings.themeId);
    return { screen: `${w.innerWidth} x ${w.innerHeight}`, zoom: String(Math.round((w.devicePixelRatio || 1) * 100) / 100), theme: ctx.settings.themeId === 'system' ? 'system' : t ? t.name : 'one of my own', motion: ctx.settings.images.animate ? String(ctx.settings.images.animate) : '', language: n.language || '' };
  }
  /** A picture made smaller and drawn anew, so that nothing but what is seen goes along. */
  /** The form. Everything that would be sent stands in it; nothing is sent before Send, and what was written stays, also when the page is closed, until it has arrived or is emptied. */
  function feedback(ctx, k, kind) {
    const { h, btn, field } = k, view = (ctx.act.here() || {}).view, held = ctx.ui.feedback && ctx.ui.feedback.scope === ctx.scope ? ctx.ui.feedback : null, d = ctx.ui.feedback = held || { scope: ctx.scope, kind: kind || 'bug', area: PART[view] || PART[ctx.ui.from] || '', text: '', contact: '', write: false, more: false }; if (kind) d.kind = kind;
    const b = box(ctx, k, 'Send feedback'), say = h('p', { class: 'small', role: 'status' }), tell = (t, bad) => { say.className = bad ? 'notice small' : 'small'; say.setAttribute('role', bad ? 'alert' : 'status'); say.textContent = t; };
    const version = root.chrome && chrome.runtime && chrome.runtime.getManifest ? chrome.runtime.getManifest().version : '', more = details(ctx), error = root.NexusTrouble ? root.NexusTrouble.last() : '', names = { screen: 'Window', zoom: 'Scale', theme: 'Theme', motion: 'Animation', language: 'Language' }; let sys = { platform: '', browser: '' };
    const along = h('p', { class: 'small muted' }), list = () => { along.textContent = 'Sent with it: ' + ['Nexus ' + version, sys.browser, sys.platform, 'the time', d.kind === 'bug' && error && `the last error (${error})`].filter(Boolean).join(', ') + '.'; }; list(); const known = machine(ctx).then((m) => { sys = m; list(); }, () => {});
    const text = h('textarea', { rows: 6, maxlength: 4000, on: { input: () => { d.text = text.value; } } }), about = () => { text.placeholder = ASK[d.kind]; list(); }; text.value = d.text; about();
    const area = h('select', { on: { change: () => { d.area = area.value; } } }, AREAS.map(([v, t]) => h('option', { value: v }, t))); area.value = d.area;
    const may = (key, words) => h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: d[key], on: { change: (e) => { d[key] = e.target.checked; } } }), h('span', {}, words));
    const reach = h('div', { class: 'stack', style: { gap: '6px' } }), contact = h('input', { type: 'email', maxlength: 120, autocomplete: 'off', on: { input: () => { d.contact = contact.value; allow(); } } }), allow = () => { const on = !!d.contact.trim(), has = reach.childNodes.length > 1; if (on !== has) U.setChildren(reach, U.kids([reach.firstChild, on ? may('write', 'Send this address, only for an answer to this.') : null])); }; contact.value = d.contact; reach.append(field('Email (optional)', contact, 'The answer also shows up at the top of Home.')); allow();
    // Kept while it is written, for this account and in this browser only.
    let wait = 0; const put = (m, item) => ask(ctx, 'nxFeedback', { action: m, item }).catch(() => ({ ok: false })), keep = () => { clearTimeout(wait); wait = 0; return put('keep', { kind: d.kind, area: d.area, text: d.text, contact: d.contact, more: d.more, id: d.id, receipt: d.receipt, same: d.same }); }, soon = () => { clearTimeout(wait); wait = setTimeout(keep, 500); };
    const inside = h('div', { class: 'stack', on: { change: () => { tell(''); soon(); }, input: soon, click: soon } }), lock = (on) => { for (const x of inside.querySelectorAll('input,textarea,select,button')) x.disabled = on; };
    const send = btn('Send', async () => {
      const stop = (t, at) => { tell(t, true); if (at) at.focus(); }; if (d.text.trim().length < 5) return stop('Write a few words first.', text); const way = d.contact.trim(); if (way && !/^[^\s@<>()",;:]+@[^\s@]+\.[^\s@.]+$/.test(way)) return stop('That doesn’t look like an email address. Fix it or leave it empty.', contact);
      if (way && !d.write) return stop('Tick the box under your address, or leave the address out.', reach.querySelector('input[type=checkbox]'));
      const clean = root.NexusScrub.personal(root.NexusScrub.scrub(d.text)); if (clean !== d.text) { text.value = d.text = clean; return stop('Something private (like an address, number or code) was taken out. Read it over and then press Send.', text); }
      send.disabled = true; lock(true); send.textContent = 'Sending…'; tell(''); await known;
      const item = { kind: d.kind, area: d.area, text: d.text.trim(), contact: way, platform: sys.platform, error: d.kind === 'bug' ? error : '', about: { browser: sys.browser, ...(d.more ? more : {}) } }, same = JSON.stringify(item);
      // Tried again after a lost answer it is the same report, and arrives once. Changed in between, it is another.
      if (d.same !== same || !d.id || !d.receipt) { d.same = same; d.id = [...random(16)].map((x) => x.toString(16).padStart(2, '0')).join(''); d.receipt = btoa(String.fromCharCode(...random(32))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=/g, ''); }
      await keep(); const r = await ask(ctx, 'nxFeedback', { action: 'send', item: { id: d.id, receipt: d.receipt, ...item } }).catch(() => ({ ok: false, error: 'Nexus did not answer. Reload this page and try again.' }));
      if (!r.ok) { lock(false); send.disabled = false; send.textContent = 'Try again'; tell(`Not sent. ${r.error} What you wrote is still here.`, true); send.focus(); return; }
      clearTimeout(wait); ctx.ui.feedback = null; ctx.ui['svc-sent'] = null; const done = btn('Done', () => { b.close(); ctx.act.rerender(); }, { kind: 'primary' });
      U.setChildren(b.body, [h('div', { class: 'stack fbdone', role: 'status' }, h('h3', {}, 'It arrived. Thank you.'), h('p', { class: 'small' }, r.kept === false ? 'I read all of these. Nexus couldn’t save this one in your list, so keep this code. It’s the only way to see the answer or delete it later, on the feedback page of the Nexus website.' : r.code ? 'I read all of these. Nexus doesn’t know which account this is, so keep this code. With it you can see the answer or delete it later, on the feedback page of the Nexus website.' : 'I read all of these. The answer shows up in Settings, About, and you can take it back there too.')), r.code ? ownCode(ctx, k, r.code) : '', h('div', { class: 'row' }, done)]); done.focus();
    }, { kind: 'primary' });
    inside.append(h('div', { class: 'seg', role: 'group', 'aria-label': 'About' }, KINDS.map(([id, name]) => { const c = k.chip(name, d.kind === id, () => { d.kind = id; about(); for (const x of c.parentElement.children) x.setAttribute('aria-pressed', String(x === c)); }); return c; })), field('Your message', text), field('Which part of Nexus?', area), reach,
      h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: d.more, on: { change: (e) => { d.more = e.target.checked; } } }), h('span', {}, 'Also send how Nexus is set up', h('span', { class: 'small muted fbmore' }, Object.entries(more).filter(([, v]) => v).map(([n, v]) => `${names[n]} ${v}`).join(', ')))));
    b.body.append(inside, along, h('p', { class: 'small muted' }, 'Nexus doesn’t add your name, school, courses, grades or schoolwork, so don’t put them in your message either.'), say, h('div', { class: 'row' }, send, btn('Cancel', b.close, { kind: 'quiet' }))); b.ready();
    if (!held) put('draft').then((r) => { const o = r && r.draft; if (!o || d.text || d.contact || !b.el.isConnected) return; Object.assign(d, o); ctx.act.host().querySelector(':scope>.modalback.over') === b.el && (b.close(), feedback(ctx, k), root.queueMicrotask(() => { const p = ctx.act.host().querySelector(':scope>.modalback.over p[role=status]'); if (p) p.textContent = 'Not sent yet. This is what you wrote before.'; })); });
  }
  /** The code of a report that is in no list. Whoever has it can read the answer and delete the report, nothing else. */
  function ownCode(ctx, k, code) {
    const { h, btn } = k, said = h('p', { class: 'small muted', role: 'status' }), box = h('textarea', { rows: 2, readonly: true, spellcheck: 'false', class: 'linkcode', 'aria-label': 'Code of this report' }); box.value = code;
    return h('div', { class: 'stack' }, box, h('div', { class: 'row' }, btn('Copy', async () => { try { await ctx.doc.defaultView.navigator.clipboard.writeText(code); said.textContent = 'Copied.'; } catch (_) { box.select(); said.textContent = 'Select the code and copy it.'; } }),
      btn('Save as a file', () => { const a = ctx.doc.createElement('a'); a.href = URL.createObjectURL(new Blob(['Your Nexus feedback code\n\n' + code + '\n\nUse it at https://nexus-for-school.pages.dev/feedback to see the answer or delete the report. Keep it to yourself.\n'], { type: 'text/plain' })); a.download = 'nexus-feedback-code.txt'; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 9000); said.textContent = 'Saved to your downloads.'; })), said);
  }
  /** What was sent from here and what became of it. The service is asked only when the student presses the button. */
  function sentCard(ctx, k) {
    const { h, btn } = k, list = h('ul', { class: 'list' }), note = h('div', { class: 'stack', role: 'status', hidden: true }), look = btn('Check for answers', () => busy(look, async () => {
      const r = await ask(ctx, 'nxFeedback', { action: 'check' }), n = r.ok ? await ask(ctx, 'nxFeedback', { action: 'notices' }) : {}; if (r.ok) { draw(r.items); ctx.ui.replies = null; } note.hidden = false;
      U.setChildren(note, !r.ok ? [h('p', { class: 'notice small' }, r.error)] : n.items && n.items.length ? n.items.map((x) => h('p', { class: 'notice small' }, h('b', {}, x.title), x.text ? ' ' + x.text : '')) : [h('p', { class: 'small muted' }, r.items.some((x) => x.reply) ? 'Up to date.' : 'No answer yet.')]);
    })), card = h('div', { class: 'card stack' }, h('h2', {}, 'Feedback'), h('p', { class: 'small muted' }, 'You can send a bug or an idea here. You don’t need an account or email.'), h('div', { class: 'row' }, btn('Send feedback', () => feedback(ctx, k), { kind: 'primary' }), look), note, list); look.style.display = 'none';
    let every = false; const draw = (l) => { look.style.display = l.length ? '' : 'none'; U.setChildren(list, [...l.slice(0, every ? l.length : 8).map((x) => h('li', {}, h('div', { class: 'row between' }, h('span', { class: 'small' }, x.text), h('span', { class: 'row small muted' }, STATE[x.status] || 'Sent', x.status === 'gone' ? null : btn('Take back', async () => { if (!await ctx.act.confirm('Delete this from the service?')) return; const r = await ask(ctx, 'nxFeedback', { action: 'takeBack', id: x.id }); if (r.ok) draw(l.filter((y) => y !== x)); else ctx.act.toast(r.error); }, { kind: 'quiet' }))), x.reply ? h('p', { class: 'small notice info' }, x.reply) : null)), ...(every || l.length <= 8 ? [] : [h('li', {}, btn(`Show all ${l.length}`, () => { every = true; draw(l); }, { kind: 'quiet' }))])]); };
    ask(ctx, 'nxFeedback', { action: 'list' }).then((r) => { if (r.ok) draw(r.items); }); return card;
  }

  // ---------- themes from others
  /** The gallery's state in Studio: loads a page at a time, asks again when the words change. */
  function gallery(ctx, m) {
    const g = m.shared = m.shared || { q: null, items: [], next: '', state: 'new' }, q = (m.q || '').trim(), load = async (fresh) => {
      const mine = g.turn = (g.turn || 0) + 1; g.state = 'loading'; if (fresh) { g.q = q; g.items = []; g.next = ''; } const r = await ask(ctx, 'nxCommunity', { action: 'find', what: 'themes', query: q, cursor: g.next }); if (mine !== g.turn) return;
      g.state = !r.ok ? 'failed' : r.open === false ? 'closed' : 'ready'; g.error = r.error || ''; if (r.ok) { g.items.push(...r.items.map(root.NexusGallery.check).filter(Boolean)); g.next = r.next || ''; } m.key = ''; ctx.act.rerender(); };
    if (g.q !== q) { g.q = q; clearTimeout(g.wait); g.state = 'loading'; g.wait = setTimeout(() => load(true), g.items.length || q ? 300 : 0); } g.more = g.next && g.state === 'ready' ? () => load(false) : null; g.again = () => load(true); return g;
  }
  const LICENSE = { 'CC0': 'Do anything with it (CC0)', 'CC BY': 'Use and change it, naming you (CC BY)', 'CC BY-SA': 'Use and change it, naming you, on the same terms (CC BY-SA)', 'CC BY-NC': 'Use and change it, naming you, not for money (CC BY-NC)', 'All rights reserved': 'Only use it in Nexus' };
  const REASONS = [['copied', 'It uses somebody’s work without permission'], ['offensive', 'It is hurtful or not fit for school'], ['personal', 'It gives away something private'], ['wrong', 'It is wrong or misleading'], ['other', 'Something else']];
  function report(ctx, k, id, rev) {
    const { h, btn, field } = k, b = box(ctx, k, 'Report this', true), why = h('select', {}, REASONS.map(([v, t]) => h('option', { value: v }, t))), text = h('textarea', { rows: 3, maxlength: 500 }), say = h('p', { class: 'small', role: 'status' });
    const send = btn('Send report', () => busy(send, async () => { const r = await ask(ctx, 'nxCommunity', { action: 'report', id, rev, item: { reason: why.value, text: text.value } }); if (r.ok) { b.close(); ctx.act.toast('Thank you. It will be looked at.'); } else say.textContent = r.error; }), { kind: 'primary' }); b.body.append(field('What is wrong with it?', why), field('Anything to add (optional)', text), say, h('div', { class: 'row' }, send)); b.ready();
  }
  /** One theme from the gallery: seen large, then taken. It becomes one of your own, and the look worn before stays one press away. */
  function theme(ctx, k, x, big, wear) {
    const { h, btn } = k, b = box(ctx, k, x.theme.name), full = ctx.settings.customThemes.length >= root.NexusThemes.MAX_CUSTOM, use = btn('Use this theme', async () => { await wear(x); b.close(); }, { kind: 'primary' }); use.disabled = full;
    b.body.append(...U.kids([h('div', { class: 'svcbig' }, big), h('p', { class: 'small muted' }, [x.by && 'By ' + x.by, x.license && 'You may ' + (LICENSE[x.license] || x.license).replace(/^\w/, (w) => w.toLowerCase())].filter(Boolean).join(' · ')), full ? h('p', { class: 'small' }, `You keep ${root.NexusThemes.MAX_CUSTOM} themes already. Delete one under Yours first.`) : null, h('div', { class: 'row' }, use, btn('Report', () => { b.close(); report(ctx, k, x.id, x.rev); }, { kind: 'quiet' }))])); use.focus();
  }
  /** Publishing one of your own themes, or your school's days. */
  function publish(ctx, k, what, v) {
    if (what === 'schedules' && !root.NexusTimetable.toPlan(v, {}, [])) return ctx.act.toast('A schedule of two different weeks cannot be shared yet.');
    const { h, btn, field } = k, themeIt = what === 'themes', b = box(ctx, k, themeIt ? 'Publish “' + v.name + '”' : 'Share your school’s schedule'), say = h('p', { class: 'small', role: 'status' }), input = (o) => h('input', { type: 'text', autocomplete: 'off', ...o }), by = input({ maxlength: 40 }), tags = input({ maxlength: 80 }), license = h('select', {}, root.NexusThemes.LICENSES.map((l) => h('option', { value: l }, LICENSE[l] || l))), own = h('input', { type: 'checkbox' }), S = {};
    // Which days off are the school's is for the student to say; a longer one most likely is.
    const off = themeIt ? [] : (v.exceptions || []).filter((e) => e.kind === 'closed'), long = (e) => Date.parse(e.end || e.start) - Date.parse(e.start) >= 2 * 86400000, ticks = off.map((e) => h('input', { type: 'checkbox', checked: long(e) }));
    const planNow = () => root.NexusTimetable.toPlan(v, Object.fromEntries(Object.entries(S).map(([n, e]) => [n, e.value])), off.filter((e, i) => ticks[i].checked).map((e) => e.id));
    const part = (key, name, hint, o = {}) => field(name, S[key] = input({ maxlength: 80, ...o }), hint);
    const send = btn('Send for review', () => busy(send, async () => {
      let item; if (themeIt) { if (!own.checked) { say.textContent = 'Confirm that it is yours to share.'; return; } item = { theme: v, by: by.value, tags: tags.value, license: license.value, own: true }; }
      else { const c = root.NexusSchoolPlan.check(planNow() || {}); if (!c.ok) { say.textContent = c.errors[0]; return; } item = { plan: c.plan }; }
      say.textContent = 'Sending…'; const r = await ask(ctx, 'nxCommunity', { action: 'publish', what, item }); if (!r.ok) { say.textContent = r.error; return; } b.close(); ctx.act.toast('Sent. It appears once it has been looked at.'); }), { kind: 'primary' });
    b.body.append(...U.kids(themeIt ? [field('Made by (optional)', by, 'A name others may see. Not your real one, if you prefer.'), field('Words to find it by', tags), field('Others may', license), h('label', { class: 'check' }, own, h('span', {}, 'I made this, and what it shows is mine or free to use'))]
      : [h('p', { class: 'small' }, 'Day types, bell times and the first and last day are shared. Your classes, rooms and teachers are left out.'), part('name', 'School'), h('div', { class: 'grid2' }, part('city', 'City'), part('region', 'State')), part('part', 'Part of the school (optional)', 'Upper School, for example.'), part('source', 'Page where the school shows its bells (optional)', 'Makes checking it much faster.', { maxlength: 200, placeholder: 'https://' }),
        off.length ? h('div', { class: 'stack', style: { gap: '6px' } }, h('h3', {}, 'Days the whole school is off'), off.map((e, i) => h('label', { class: 'check' }, ticks[i], h('span', {}, e.name || 'No school', h('span', { class: 'small muted' }, ' ' + days(e.start) + (e.end && e.end !== e.start ? ' – ' + days(e.end) : '')))))) : null,
        h('details', { class: 'fillbox' }, h('summary', {}, 'Days and times that are sent'), h('ul', { class: 'bullets small muted' }, ((planNow() || {}).days || []).map(([n, l]) => h('li', {}, n + ': ' + l.map((b) => `${b[0]} ${new Date(2000, 0, 1, Math.floor(b[2] / 60), b[2] % 60).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })}`).join(', '))))) ]), h('p', { class: 'small muted' }, 'It is looked at before anyone else sees it. You can withdraw it at any time.'), say, h('div', { class: 'row' }, send, btn('Cancel', b.close, { kind: 'quiet' }))); b.ready();
  }
  /** Finds a school others have set up. `use(plan)` takes it. */
  function schools(ctx, k, use) {
    const { h, btn } = k, b = box(ctx, k, 'Find your school'), list = h('ul', { class: 'list' }), say = h('p', { class: 'small muted', role: 'status' }), q = h('input', { type: 'search', placeholder: 'School or city', 'aria-label': 'School or city', on: { input: () => { clearTimeout(t); t = setTimeout(find, 300); } } }); let t = null, turn = 0;
    const find = async () => { const mine = ++turn, w = q.value.trim(); if (w.length < 2) { U.setChildren(list, []); say.textContent = ''; return; } say.textContent = 'Looking…'; const r = await ask(ctx, 'nxCommunity', { action: 'find', what: 'schedules', query: w }); if (mine !== turn) return; const l = r.ok ? r.items.map((x) => ({ ...x, c: root.NexusSchoolPlan.check(x.plan) })).filter((x) => x.c.ok) : []; say.textContent = !r.ok ? r.error : l.length ? '' : 'No school by that name yet. Set yours up, then share it for others.';
      U.setChildren(list, l.map(({ c: { plan }, id, rev }) => h('li', { class: 'row between' }, h('span', {}, h('b', {}, root.NexusSchoolPlan.title(plan)), h('span', { class: 'small muted' }, ` ${plan.school.city}, ${plan.school.region} · ${root.NexusSchoolPlan.year(plan)} · ${plan.days.length === 1 ? 'same every day' : plan.days.length + ' day types'}`)), h('span', { class: 'row' }, btn('Use', () => { b.close(); use(plan); }, { kind: 'primary' }), btn('Report', () => { b.close(); report(ctx, k, id, rev); }, { kind: 'quiet' }))))); };
    b.body.append(q, say, list); b.ready();
  }
  /** What you published, and what became of it. */
  function publishedCard(ctx, k) {
    const { h, btn } = k, list = h('ul', { class: 'list' }), card = h('div', { class: 'card stack', hidden: true }, h('h2', {}, 'What you published'), list), W = { waiting: 'Being looked at', approved: 'Published', refused: 'Not published', withdrawn: 'Withdrawn', removed: 'Taken down' };
    if (ctx.env !== 'page') ask(ctx, 'nxCommunity', { action: 'mine' }).then((r) => { if (!r.ok || !(r.items || []).length) return; card.hidden = false; U.setChildren(list, r.items.map((x) => h('li', {}, h('div', { class: 'row between' }, h('span', {}, h('b', {}, x.title), h('span', { class: 'small muted' }, ' ' + (W[x.state === 'open' || !x.state ? x.status : x.state] || ''))), x.state && x.state !== 'open' ? null : btn('Withdraw', async (e) => { if (!await ctx.act.confirm('Withdraw “' + x.title + '”? Nobody finds it any more. Those who have it keep it.')) return; const w = await ask(ctx, 'nxCommunity', { action: 'withdraw', what: x.kind === 'schedule' ? 'schedules' : 'themes', id: x.id }); if (w.ok) (e && e.target ? e.target.closest('li') : list.firstChild).remove(); else ctx.act.toast(w.error); }, { kind: 'quiet' })), x.reason ? h('p', { class: 'small' }, x.reason) : null))); }); return card;
  }
  /** Private beta: where the service is being tried out. Only on Nexus's own page; empty means the built-in address, which there is none of yet. */
  function address(ctx, k) {
    const { h, btn, field } = k; if (ctx.env === 'page' || root.NexusUtil.STORE) return null; const input = h('input', { type: 'text', spellcheck: 'false', autocomplete: 'off', placeholder: 'https://' }), say = h('p', { class: 'small', role: 'status' });
    ctx.act.service('nxService', {}).then((r) => { if (r && r.ok && r.test) input.value = r.base; });
    const save = btn('Use this address', () => busy(save, async () => { const r = await ask(ctx, 'nxService', { base: input.value.trim() }); say.textContent = r.ok ? (input.value.trim() ? 'Connected.' : 'Removed.') : r.error; if (r.ok) ctx.act.rerender(); }));
    return h('details', { class: 'fillbox' }, h('summary', {}, 'Test service'), h('div', { class: 'stack' }, field('Address', input, 'Only for trying out accounts, feedback and the gallery before they open.'), h('div', { class: 'row' }, save), say));
  }
  root.NexusViewsServiceStyles = `
.nx .modal.svc{width:min(640px,100%)}.nx .modal.svc.small1{width:min(500px,100%)}.nx .modal.svc>.between{flex-wrap:nowrap}.nx .modal.svc>.between h2{margin:0;overflow-wrap:anywhere;min-width:0}
.nx .bigcode{font-family:ui-monospace,Menlo,monospace;font-size:1.12em;line-height:1.7;letter-spacing:.04em;overflow-wrap:anywhere;user-select:all;padding:12px 14px;border:1px solid var(--nx-border);border-radius:var(--nx-radius);background:var(--nx-surface2);margin:0}
.nx .linkcode{font-family:ui-monospace,Menlo,monospace;font-size:.86em;min-height:110px;overflow-wrap:anywhere;word-break:break-all}
.nx .svcbig{display:block;border-radius:var(--nx-card-radius);overflow:hidden;border:1px solid var(--nx-border);aspect-ratio:16/10}.nx .svcbig>*{width:100%;height:100%;display:block}
.nx .fbmore{display:block}.nx .fbdone h3{margin:0}
.nx .grid2.end{align-items:end}.nx .modal.svc input[type=search]{width:100%}
`;
  /** Google Calendar beside the school's (core/googledays.js). Nothing is drawn until the worker says that it is offered. */
  const googleDays = (ctx, k) => once(ctx, 'googleDays', () => {
    const { h, btn } = k, at = h('div', {}), say = h('p', { class: 'small', role: 'status' }), ask2 = (action, m) => ask(ctx, 'nxDays', { action, ...m });
    const run = (label, work, kind) => { const b = btn(label, () => busy(b, async () => { say.textContent = ''; draw(await work()); }), { kind }); return b; };
    const google = (label) => run(label, async () => (await ctx.act.requestPermission('identity') ? ask2('google') : { ok: false, error: 'Chrome has to let Nexus open Google’s sign-in page. Press it again and choose Allow.' }), 'primary');
    const draw = (r) => {
      if (!r || !r.ok) { say.textContent = (r && r.error) || ''; if (r && r.offered && !at.firstChild) U.setChildren(at, h('div', { class: 'card stack' }, h('h2', {}, 'Google Calendar'), say)); return; } if (!r.offered) { U.setChildren(at); return; }
      U.setChildren(at, h('div', { class: 'card stack', 'data-nx-google-days': '1' }, h('h2', {}, 'Google Calendar'), ...(r.on ? [h('p', { class: 'small muted' }, r.email), r.words ? h('p', { class: 'notice small' }, r.words) : null,
        ...r.calendars.map((c) => h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: c.on, on: { change: async (e) => { say.textContent = ''; draw(await ask2('show', { id: c.id, on: e.target.checked })); } } }), k.dot(c.color), h('span', {}, c.title))), say,
        h('div', { class: 'row' }, r.trouble === 'google' || r.trouble === 'school' ? google('Sign in again') : null, run('Stop showing it', async () => (await ctx.act.confirm('Stop showing Google Calendar? Nothing in your Google Calendar changes.') ? ask2('leave') : ask2('state')), 'quiet')), h('p', { class: 'small muted' }, 'Nexus can only read these. They stay in this browser, so your other devices have their own switch.')]
        : [h('p', { class: 'small' }, 'Your Google events beside your classes and deadlines. Nexus can only read them, and it can be a different Google account than the one you sync with.'), say, h('div', { class: 'row' }, google('Show my Google Calendar'))])));
    };
    if (ctx.drive) ask2('state').then(draw); return at;
  });
  /** Schoolwork into Google Calendar (core/calexport.js): a switch of its own, beside the one above. */
  const googlePut = (ctx, k) => once(ctx, 'googlePut', () => {
    const { h, btn } = k, at = h('div', {}), say = h('p', { class: 'small', role: 'status' }), ask2 = (action, m) => ask(ctx, 'nxPut', { action, ...m }); let open = false;
    const run = (label, work, kind) => { const b = btn(label, () => busy(b, async () => { say.textContent = ''; draw(await work()); }), { kind }); return b; }, tick = (title, on, set) => h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: on, on: { change: async (e) => { say.textContent = ''; draw(await set(e.target.checked)); } } }), h('span', {}, title));
    const google = (label) => run(label, async () => (await ctx.act.requestPermission('identity') ? ask2('google') : { ok: false, error: 'Chrome has to let Nexus open Google’s sign-in page. Press it again and choose Allow.' }), 'primary');
    const draw = (r) => {
      if (!r || !r.ok) { say.textContent = (r && r.error) || ''; return; } if (!r.offered || r.off) { U.setChildren(at); return; } const put = r.standing === 'other' ? 'Add from this browser instead' : r.standing === 'emptied' ? 'Put it back' : r.out ? `Put back ${r.out} I deleted there` : '';
      U.setChildren(at, h('div', { class: 'card stack', 'data-nx-google-put': '1' }, h('h2', {}, 'Nexus to Google Calendar'), ...(r.on ? [h('p', { class: 'small muted' }, r.email), r.words ? h('p', { class: 'notice small' }, r.words) : null, r.again || put ? h('div', { class: 'row' }, r.again ? google('Sign in again') : null, put ? run(put, () => ask2('take')) : null) : null,
        ...r.kinds.map((x) => tick(x.label, x.on, (on) => ask2('kind', { id: x.id, on }))), tick('Deadlines at the top of the day', r.allDay, (on) => ask2('allDay', { on })),
        r.courses.length ? h('details', { class: 'fillbox', open, on: { toggle: (e) => { open = e.target.open; } } }, h('summary', {}, 'Classes'), h('div', { class: 'stack' }, r.courses.map((c) => tick(c.title, c.on, (on) => ask2('course', { id: c.id, on }))))) : null, say,
        h('div', { class: 'row' }, run('Stop and take it out', async () => (await ctx.act.confirm('Take your schoolwork out of Google Calendar? Your own events stay.') ? ask2('leave', { on: true }) : ask2('state')), 'quiet'), run('Stop and leave it there', () => ask2('leave', { on: false }), 'quiet'))]
        : [h('p', { class: 'small' }, 'Your deadlines show up in your own calendar and move when your teacher moves them. Nexus makes its own calendar for them, and Google only lets it change that one.'), say, h('div', { class: 'row' }, google('Add my schoolwork to Google Calendar'))])));
    };
    if (ctx.drive) ask2('state').then(draw); return at;
  });
  root.NexusViewsService = { address, googleDays, googlePut, devices, feedback, sent, gallery, theme, publish, schools, published };
})(globalThis);
