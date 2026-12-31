// For test pages opened as files, where there is no extension: stands in for the worker's reading (src/guard.js) and draws the extension's frames in
// their closed roots instead of in frames of their own. What a real page can reach is tested in a real Chrome (e2e/boundary.py), not here.
(() => {
  const c = window.chrome, area = c.storage.local, send = c.runtime.sendMessage, heard = new Set(), on = c.runtime.onMessage;
  c.runtime.sendMessage = (m, cb) => {
    if (m.type === 'nxRead' && window.__nexusLose > 0) { window.__nexusLose--; cb({ ok: false }); return undefined; }      // an answer that is lost
    if (m.type === 'nxRead') { area.get(m.keys).then((values) => cb({ ok: true, values })); return undefined; }
    return send(m, cb);
  };
  if (!c.runtime.id) c.runtime.id = 'a test page';
  const changed = (changes) => { for (const f of [...heard]) f({ type: 'nxChanged', keys: Object.keys(changes) }, {}, () => {}); };
  c.runtime.onMessage = { addListener(f) { if (!heard.size) c.storage.onChanged.addListener(changed); heard.add(f); if (on) on.addListener(f); }, removeListener(f) { heard.delete(f); if (!heard.size) c.storage.onChanged.removeListener(changed); if (on) on.removeListener(f); } };
  window.__nexusHeard = heard;
  window.__nexusFrame = (kind, { css, start, on: hears, who }) => {
    const el = document.createElement('div'), host = document.createElement('div'); el.className = 'frame-' + kind; el.setAttribute('style', css); el.append(host); let listen = null, made = null, dead = false;
    const f = { el, of: who.userId, check() {}, post(m) { if (listen) listen(structuredClone(m)); }, destroy() { dead = true; if (made) made.destroy(); el.remove(); },
      get app() { return made && made.app; } };
    setTimeout(() => {
      if (dead) return;
      made = NexusFrame.mount({ kind, doc: document, host, styleTarget: el.getRootNode(), who, start: start(), area, confirm: (t) => window.confirm(t), port: { post: (m) => { if (!dead && hears[m.type]) hears[m.type](JSON.parse(JSON.stringify(m))); }, listen: (g) => { listen = g; } },
        send: (m) => new Promise((resolve) => { c.runtime.sendMessage(m, (r) => resolve(r)); }) });
    }, 0);
    return f;
  };
})();
