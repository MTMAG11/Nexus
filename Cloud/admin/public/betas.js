// Beta releases: written here, shown on the website's Beta Program page as soon as they are published.
import { ago, api, ask, doing, field, h, head, row, table, tag, when } from './kit.js';
const SITE = 'https://nexus-for-school.pages.dev/beta', STATE = { draft: ['Draft', ''], live: ['Published', 'ok'], withdrawn: ['Withdrawn', 'warn'] };
const draw = () => window.dispatchEvent(new Event('draw')), name = (x) => x.version + (x.build ? `, build ${x.build}` : ''), today = () => { const d = new Date(); return new Date(d - d.getTimezoneOffset() * 6e4).toISOString().slice(0, 10); };
export async function betas(id, to) {
  const v = await api('betas'), x = id === 'new' ? { version: v.items[0]?.version || '1.5.0', build: '', day: today(), url: '', notes: '', issues: '', status: 'draft' } : v.items.find((y) => y.id === id); if (x) return [edit(x, v, to)].flat();
  const top = v.items.find((y) => y.id === v.shown);
  return [head('Beta releases', h('button', { className: 'go', onclick: () => to('betas/new') }, 'New beta')), h('p', { className: 'soft' }, 'The newest published one is on the ', h('a', { href: SITE, target: '_blank', rel: 'noopener' }, 'Beta Program page'), '. A change is there within a minute or two.'),
    h('section', { className: 'card' }, h('h2', {}, 'On the website now'), top ? h('p', {}, h('b', {}, 'Nexus ' + name(top)), ' ', h('a', { href: top.url, target: '_blank', rel: 'noopener noreferrer' }, 'Open its download')) : h('p', {}, 'None. The page says that there is no beta right now.')),
    v.items.length ? h('section', { className: 'card flat' }, table(['Version', 'State', 'Released', 'Changed', ''], v.items.map((y) => row(h('b', {}, name(y)), tag(...STATE[y.status]), h('td', { className: 'soft' }, y.day || '–'), h('td', { className: 'soft', title: when(y.changed) }, ago(y.changed)), h('a', { href: '#betas/' + y.id }, 'Edit'))))) : h('p', { className: 'card none' }, 'No betas yet.')];
}
function edit(x, v, to) {
  const f = { version: h('input', { value: x.version, maxLength: 20, placeholder: '1.5.0' }), build: h('input', { value: x.build, maxLength: 24, placeholder: '2026-12-31 a2a2262' }), day: h('input', { type: 'date', value: x.day }), url: h('input', { type: 'url', value: x.url, maxLength: 400, placeholder: 'https://drive.google.com/file/d/…' }), notes: h('textarea', { value: x.notes, maxLength: 6000, rows: 8 }), issues: h('textarea', { value: x.issues, maxLength: 4000, rows: 5 }) };
  const said = () => Object.fromEntries(Object.entries(f).map(([k, e]) => [k, e.value.trim()])), live = x.status === 'live', changed = () => { const s = said(); return Object.fromEntries(Object.entries(s).filter(([k, y]) => y !== x[k])); };
  const save = async (status) => { if (!x.id) { const r = await api('betas', 'POST', said()); x.id = r.id; Object.assign(x, said()); if (!status) return to('betas/' + r.id); } const c = { ...changed(), ...(status ? { status } : {}) }; if (!Object.keys(c).length) return; try { await api('betas/' + x.id, 'PATCH', c); } catch (e) { history.replaceState(null, '', '#betas/' + x.id); throw e; } to('betas/' + x.id); draw(); };
  // What is under it comes up again when the newest goes, so say which one that is.
  const under = v.items.filter((y) => y.status === 'live' && y.id !== x.id).sort((a, b) => b.published - a.published)[0];
  // Betas keep their number from build to build, so the same one is fine; it is only said.
  const same = () => v.items.find((y) => y.id !== x.id && y.status !== 'draft' && y.version === said().version);
  const publish = async () => {
    if (!said().version) throw new Error('Fill in the version first, like 1.5.0.');
    if (!await ask(`Publish Nexus ${said().version}? Everyone can see it and download it.`, 'Publish')) return;
    const y = same(); if (y && !await ask(`Just so you know, ${said().version} is the same version as an earlier beta (${name(y)}). That’s fine, people can tell them apart by the build${said().build ? ', ' + said().build : ', but you didn’t put one in'}.`, 'Publish anyway')) return;
    await save('live');
  };
  return [h('a', { className: 'back', href: '#betas' }, '← Beta releases'), head(x.id ? 'Nexus ' + name(x) : 'New beta', tag(...STATE[x.status]), v.shown === x.id && x.id ? tag('On the website now', 'new') : null),
    h('section', { className: 'card' }, h('div', { className: 'fields' }, field('Version', f.version), field('Build (optional)', f.build), field('Release date', f.day)), field('Google Drive link', f.url), h('p', { className: 'soft small' }, 'In Drive, set it to “Anyone with the link” first, or nobody else can open it. Nexus can’t check that for you, so try it in a private window.'),
      field('What changed, one thing per line', f.notes), field('Known issues, one per line', f.issues), h('p', { className: 'soft small' }, 'Everyone can read all of this once it’s published.'),
      h('div', { className: 'bar' }, live ? h('button', { className: 'go', onclick: doing(async () => { if (Object.keys(changed()).length && await ask('Change what’s on the website?', 'Change it')) await save(); }) }, 'Save the changes') : h('button', { onclick: doing(() => save(), 'Saved') }, x.status === 'draft' ? 'Save draft' : 'Save'),
        live ? h('button', { className: 'bad', onclick: doing(async () => { if (await ask(`Withdraw Nexus ${name(x)}? ${v.shown !== x.id ? 'A newer one is on the website, so nobody will see a difference.' : under ? `The website goes back to ${name(under)}.` : 'The website will say there is no beta right now.'} The file in Drive stays until you delete it there.`, 'Withdraw', true)) await save('withdrawn'); }) }, 'Withdraw')
          : h('button', { className: 'go', onclick: doing(publish) }, x.status === 'draft' ? 'Publish' : 'Publish again'),
        x.id && x.status === 'draft' ? h('button', { className: 'bad', onclick: doing(async () => { if (await ask('Delete this draft?', 'Delete', true)) { await api('betas/' + x.id, 'DELETE', {}); to('betas'); } }) }, 'Delete draft') : null))];
}
