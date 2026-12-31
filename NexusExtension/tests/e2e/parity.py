#!/usr/bin/env python3
"""Lists every control a person can find in this folder's extension, by name, screen by screen, and compares two such lists: nothing may go
missing between versions without a line in docs/parity-<version>.md saying where it went.
Usage: tests/e2e/parity.py list <extension folder> <out.json>  |  tests/e2e/parity.py compare <before.json> <after.json>"""
import http.server, json, os, sys, tempfile, threading, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
ENV = '?cal=1&grades=1&scores=1&hist=101&star=1000,1003&mode=redesigned&view=home&theme=nexus-light'
VIEWS = [['home', {}], ['courses', {}], ['assignments', {'view': 'all'}], ['calendar', {}], *[['grades', {'tab': t}] for t in ('overview', 'course', 'insights', 'gpa', 'history', 'scales')],
         ['search', {'q': 'lab'}], ['library', {}], ['library', {'tab': 'notes'}], *[['settings', {'tab': t}] for t in ('appearance', 'workspace', 'schedule', 'general', 'data', 'desk', 'about')], ['home', {'make': 1}]]
# Walks a screen: its controls, then everything that opens when one is pressed, once per kind of control.
JS = r"""(async (view, params) => {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), names = new Set();
  window.confirm = () => false; window.alert = () => {}; window.prompt = () => null; window.open = () => null; globalThis.__nexusNavigate = () => {}; HTMLInputElement.prototype.showPicker = () => {};
  document.addEventListener('click', (e) => { const a = e.composedPath().find((x) => x.tagName === 'A'); if (a) e.preventDefault(); if (e.composedPath()[0].type === 'file') e.preventDefault(); }, true);
  const roots = () => ['nexus-ext-workspace', 'nexus-ext-rail'].map((i) => (globalThis.__nexusRoots && document.getElementById(i) ? __nexusRoots[i] : document.getElementById(i)?.shadowRoot)).filter(Boolean);
  const root = () => roots()[0], clean = (s) => (s || '').replace(/\s+/g, ' ').replace(/\d+/g, '#').trim().slice(0, 70);
  const nameOf = (e) => clean(e.getAttribute('aria-label') || (e.labels && [...e.labels].map((l) => l.textContent).join(' ')) || (e.tagName === 'SELECT' ? '' : e.textContent) || e.title || e.placeholder || e.type);
  const SEL = 'button,a[href],input,select,textarea,summary,[role=button]';
  const list = () => roots().flatMap((r) => [...r.querySelectorAll(SEL)]).filter((e) => e.type !== 'hidden');
  const read = () => { for (const e of list()) { names.add((e.tagName === 'A' ? 'link' : e.tagName === 'INPUT' ? e.type : e.tagName.toLowerCase()) + ' ' + nameOf(e)); if (e.tagName === 'SELECT') for (const o of e.options) names.add('option ' + clean(o.textContent)); } };
  const go = async () => { history.replaceState(null, '', location.pathname + location.search + NexusKit.formatHash('search', {})); window.dispatchEvent(new Event('hashchange')); await wait(20); history.replaceState(null, '', location.pathname + location.search + NexusKit.formatHash(view, params)); window.dispatchEvent(new Event('hashchange')); await wait(90); };
  const kept = JSON.stringify(await chrome.storage.local.get(null));
  const back = async () => { const now = await chrome.storage.local.get(null); if (JSON.stringify(now) !== kept) { const was = JSON.parse(kept), extra = Object.keys(now).filter((k) => !(k in was)); if (extra.length) await chrome.storage.local.remove(extra); await chrome.storage.local.set(was); await wait(40); } };
  await go(); await wait(300); read();
  const kind = (e) => e.tagName + '|' + nameOf(e), can = () => [...root().querySelectorAll('button,summary')].filter((e) => !e.disabled);
  const kinds = [...new Set(can().map(kind))].slice(0, 160), second = new Set();
  for (const k of kinds) { await back(); await go(); const e = can().find((x) => kind(x) === k); if (!e) continue; const had = new Set(can().map(kind)); e.click(); await wait(60); if (!root()) break; read();
    // one step further, for what only opens inside something that was just opened
    for (const k2 of [...new Set(can().map(kind))].filter((x) => !had.has(x) && !second.has(x)).slice(0, 40)) { second.add(k2); const e2 = can().find((x) => kind(x) === k2); if (!e2) continue; e2.click(); await wait(40); if (!root()) break; read(); } }
  return [...names].sort();
})"""
def listing(folder, out, views):
    from cdp import CDP, leave
    class H(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *a): super().__init__(*a, directory=folder)
        def log_message(self, *a): pass
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
    c = CDP(tempfile.mkdtemp()); s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s); found = {}
    c.send('Emulation.setDeviceMetricsOverride', {'width': 1280, 'height': 900, 'deviceScaleFactor': 1, 'mobile': False}, session=s)
    for n, (view, params) in enumerate(views):
        c.send('Page.navigate', {'url': 'http://127.0.0.1:%d/tests/visual.html%s&n=%d' % (srv.server_port, ENV, n)}, session=s)
        for _ in range(80):
            time.sleep(.1)
            try:
                if c.ev(s, "location.search.endsWith('n=%d') && !!(globalThis.__nexusRoots?.['nexus-ext-workspace']||document.getElementById('nexus-ext-workspace')?.shadowRoot)?.querySelector('main button')" % n): break
            except RuntimeError: pass
        r = c.send('Runtime.evaluate', {'expression': JS + '(%s,%s)' % (json.dumps(view), json.dumps(params)), 'awaitPromise': True, 'returnByValue': True}, s, timeout=300)
        name = view + ('/' + str(params.get('tab') or ('make' if params.get('make') else '')) if params.get('tab') or params.get('make') else '')
        if 'exceptionDetails' in r: print('  could not walk', name, json.dumps(r['exceptionDetails'])[:300]); continue
        found[name] = r['result']['value']; print('  %-22s %d' % (name, len(found[name])), flush=True)
    json.dump(found, open(out, 'w'), indent=1, ensure_ascii=False); c.close(); srv.shutdown(); leave(); sys.stdout.flush(); os._exit(0)
if __name__ == '__main__':
    if sys.argv[1] == 'part': listing(os.path.abspath(sys.argv[2]), sys.argv[3], json.loads(sys.argv[4]))
    if sys.argv[1] == 'list':      # three browsers share the screens; the heaviest are spread first
        import subprocess
        heavy = ['settings', 'home', 'courses']; order = sorted(VIEWS, key=lambda v: heavy.index(v[0]) if v[0] in heavy else 9); all_ = {}; parts = [(order[i::3], '%s.%d' % (sys.argv[3], i)) for i in range(3)]
        for p in [subprocess.Popen([sys.executable, '-I', '-B', os.path.abspath(__file__), 'part', sys.argv[2], f, json.dumps(v)]) for v, f in parts]: p.wait(280)
        for _, f in parts: all_.update(json.load(open(f))); os.remove(f)
        json.dump(all_, open(sys.argv[3], 'w'), indent=1, ensure_ascii=False); sys.exit(len(all_) != len(VIEWS))
    same = lambda f: {k: [n.replace('olour', 'olor').replace('avourite', 'avorite') for n in v] for k, v in json.load(open(f)).items()}      # one spelling, so a word written the other way is not a loss
    a, b = (same(f) for f in sys.argv[2:4]); everywhere = set(sum(b.values(), [])); gone = 0
    bare = {x.split(' ', 1)[1].lower() if ' ' in x else x for x in everywhere}
    for screen, names in a.items():
        lost = [n for n in names if n not in everywhere and (n.split(' ', 1) + [''])[1].lower() not in bare]
        if lost: print(screen); [print('   ', n) for n in lost]; gone += len(lost)
    print('RESULT: %d controls by name before, %d after, %d names not found again' % (len(set(sum(a.values(), []))), len(everywhere), gone))
