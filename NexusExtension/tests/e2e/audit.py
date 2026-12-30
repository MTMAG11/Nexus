#!/usr/bin/env python3
"""Walks every Nexus screen with invented data, in every built-in theme and at three widths, and reports what a person would trip over: an error box,
a stray undefined/null/NaN, sideways scrolling, a control without a name, text that is hard to read against a plain background.
Usage: tests/e2e/audit.py [output.json]     JOBS=3 walks three parts at once; DRAW=1 draws every screen and presses nothing."""
import http.server, json, os, sys, tempfile, threading, time
from concurrent.futures import ThreadPoolExecutor
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE)); sys.path.insert(0, HERE)
from cdp import CDP, leave
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=ROOT)
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
VIEWS = [['home', {}], ['courses', {}], ['assignments', {'view': 'all'}], ['calendar', {}], *[['grades', {'tab': t}] for t in ('overview', 'course', 'insights', 'gpa', 'history', 'scales')],
         ['search', {'q': 'lab'}], ['library', {}], *[['settings', {'tab': t}] for t in ('appearance', 'workspace', 'schedule', 'general', 'data', 'desk', 'about')],
         ['home', {'make': 'layout'}], ['home', {'make': 'nav'}], ['home', {'make': 'studio'}]]
JS = r"""(async (views, themes) => {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), out = [];
  const rgb = (s) => { const m = /rgba?\(([^)]+)\)/.exec(s), c = /color\(srgb ([^)]+)\)/.exec(s); if (m) { const p = m[1].split(/[ ,/]+/).map(Number); return [p[0], p[1], p[2], p[3] === undefined ? 1 : p[3]]; } if (c) { const p = c[1].split(/[ /]+/).map(Number); return [p[0] * 255, p[1] * 255, p[2] * 255, p[3] === undefined ? 1 : p[3]]; } return null; };
  const lum = (c) => { const f = c.slice(0, 3).map((v) => { v /= 255; return v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }); return .2126 * f[0] + .7152 * f[1] + .0722 * f[2]; };
  const over = (a, b) => [0, 1, 2].map((i) => a[i] * a[3] + b[i] * (1 - a[3])).concat(1);
  const ground = (el) => { const stack = []; for (let e = el; e; e = e.parentElement || (e.getRootNode().host || null)) { const s = getComputedStyle(e); if (s.backgroundImage !== 'none') return null; const c = rgb(s.backgroundColor); if (!c) return null; if (c[3] > 0) { stack.push(c); if (c[3] >= .999) break; } if (+s.opacity < 1) return null; } let g = [255, 255, 255, 1]; for (const c of stack.reverse()) g = over(c, g); return g; };
  const root = () => document.getElementById('nexus-ext-workspace').shadowRoot;
  const errors = []; window.addEventListener('error', (e) => errors.push(e.message)); window.addEventListener('unhandledrejection', (e) => errors.push(String(e.reason)));
  for (const theme of themes) {
    if (theme) { await chrome.storage.local.set({ 'nx:settings': { ...(await chrome.storage.local.get('nx:settings'))['nx:settings'], themeId: theme } }); await wait(120); }
    for (const [view, params] of views) {
      const at = [theme, view + (params.tab || params.make ? '/' + (params.tab || 'customize-' + params.make) : '')].join(' '); errors.length = 0;
      history.replaceState(null, '', location.pathname + location.search + NexusKit.formatHash(view, params)); window.dispatchEvent(new Event('hashchange')); await wait(theme ? 60 : 220);
      for (const x of root().querySelectorAll('.nx *')) for (const y of x.getAnimations()) if (y instanceof CSSTransition) y.finish();      // a color on its way is not what a person reads
      const r = root(), text = r.querySelector('.nx').innerText || '';
      const say = (what, detail) => out.push([innerWidth, at, what, String(detail).slice(0, 160)]);
      if (errors.length) say('error', errors.join(' | '));
      if (/This screen could not be drawn/.test(text)) say('error box', text.slice(0, 200));
      const stray = /(^|[\s(:])(undefined|null|NaN|\[object Object\]|Invalid Date)([\s).,:%]|$)/.exec(text); if (stray) say('stray', text.slice(Math.max(0, stray.index - 40), stray.index + 40).replace(/\s+/g, ' '));
      if (document.documentElement.scrollWidth > innerWidth + 1) { let worst = null; for (const e of r.querySelectorAll('*')) { const b = e.getBoundingClientRect(); if (b.right > innerWidth + 1 && b.width && (!worst || b.right > worst[0])) worst = [b.right, e.tagName + '.' + e.className]; } say('sideways', document.documentElement.scrollWidth + ' ' + worst); }
      // Something in the flow that sticks out below its box lies under, or on, whatever comes next.
      for (const e of r.querySelectorAll('main *')) { const st = getComputedStyle(e); if (!e.offsetParent || (e.tagName === 'DETAILS' && !e.open) || st.overflowY !== 'visible' || st.display === 'inline' || st.display === 'contents') continue; const b = e.getBoundingClientRect(); if (b.height < 2) continue; for (const k of e.children) { const s = getComputedStyle(k); if (s.position === 'absolute' || s.position === 'fixed' || s.display === 'inline' || s.float !== 'none') continue; const d = k.getBoundingClientRect(); if (d.height && d.bottom > b.bottom + 6) { say('spills', e.tagName + '.' + e.className + ' > ' + k.tagName + '.' + k.className + ' by ' + Math.round(d.bottom - b.bottom)); break; } } }
      const seen = new Set();
      for (const e of r.querySelectorAll('button,a[href],input,select,textarea,[role=button]')) { if (!e.offsetParent || e.type === 'hidden') continue; const n = (e.getAttribute('aria-label') || e.title || e.innerText || e.textContent || e.placeholder || (e.labels && [...e.labels].map((l) => l.textContent).join(' ')) || '').trim(); if (!n) { const k = e.outerHTML.slice(0, 120); if (!seen.has(k)) { seen.add(k); say('no name', k); } } }
      for (const e of r.querySelectorAll('*')) {
        const own = [...e.childNodes].filter((x) => x.nodeType === 3 && x.nodeValue.trim()).map((x) => x.nodeValue.trim()).join(' '); if (!own || !e.offsetParent || e.closest('[aria-hidden=true],[disabled],.bye,.cover,.banner,.lpick,.medpick,option,style')) continue;
        const s = getComputedStyle(e), c = rgb(s.color), g = ground(e); if (!c || !g || +s.opacity < 1) continue;
        const a = lum(over(c, g)), b = lum(g), ratio = (Math.max(a, b) + .05) / (Math.min(a, b) + .05), px = parseFloat(s.fontSize), big = px >= 24 || (px >= 18.66 && +s.fontWeight >= 700);
        if (ratio < (big ? 3 : 4.5) - .05) { const k = theme + e.className + s.color; if (!seen.has(k)) { seen.add(k); say('contrast ' + ratio.toFixed(2), e.tagName + '.' + e.className + ' ' + own.slice(0, 40)); } }
      }
    }
  }
  return out;
})"""
# Presses every control of every screen once, one at a time, each on a freshly drawn screen. Nothing may throw, blank the screen or leave the page.
PRESS = r"""(async (views) => {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), out = [], errors = []; let pressed = 0;
  window.addEventListener('error', (e) => errors.push(e.message)); window.addEventListener('unhandledrejection', (e) => errors.push(String(e.reason && e.reason.stack || e.reason)));
  window.confirm = (m) => /without keeping these changes/.test(m); window.alert = () => {}; window.prompt = () => null; window.open = () => null; globalThis.__nexusNavigate = () => {}; HTMLInputElement.prototype.showPicker = () => {};
  document.addEventListener('click', (e) => { const a = e.composedPath().find((x) => x.tagName === 'A'); if (a) e.preventDefault(); if (e.composedPath()[0].type === 'file') e.preventDefault(); }, true);
  const root = () => document.getElementById('nexus-ext-workspace').shadowRoot;
  const go = async (view, params) => { const open = [...root().querySelectorAll('.mk button')].find((b) => b.textContent.trim() === 'Cancel'); if (open) { open.click(); await wait(300); } history.replaceState(null, '', location.pathname + location.search + NexusKit.formatHash('search', {})); window.dispatchEvent(new Event('hashchange')); await wait(8); history.replaceState(null, '', location.pathname + location.search + NexusKit.formatHash(view, params)); window.dispatchEvent(new Event('hashchange')); await wait(25); };
  const SEL = views.some((v) => v[1].make) ? '.mk button,.mk select,.mk input,.mk summary' : 'main button,main select,main input,main textarea,main summary';
  // Every press starts from the same stored data: a control pressed earlier must not change what is there to press.
  const kept = JSON.parse(JSON.stringify(await chrome.storage.local.get(null))), was = JSON.stringify(kept);
  const back = async () => { const now = await chrome.storage.local.get(null); if (JSON.stringify(now) === was) return; const extra = Object.keys(now).filter((k) => !(k in kept)); if (extra.length) await chrome.storage.local.remove(extra); await chrome.storage.local.set(JSON.parse(was)); await wait(40); };
  for (let v = 0; v < views.length; v++) {
    const [view, params, left] = views[v]; await back(); await go(view, params); await wait(300);
    // Controls are found again by what they are, not by their place in a list that may have changed. One that cannot be found is reported, never skipped.
    const nameOf = (e) => (e.getAttribute('aria-label') || e.textContent || e.type || '').trim().slice(0, 40);
    const kindOf = (e) => e.tagName + e.className + (e.closest('[class]') || e).className + nameOf(e).replace(/\\d+/g, '#');
    const all = () => [...root().querySelectorAll(SEL)].filter((e) => !e.disabled), kinds = left || [...new Set(all().map(kindOf))];
    if (!kinds.length) out.push([innerWidth, view, 'press nothing here', '']);
    for (let q = 0; q < kinds.length; q++) {
      const kind = kinds[q];
      await back(); await go(view, params); let e; for (let n = 0; n < 12 && !(e = all().find((x) => kindOf(x) === kind)); n++) await wait(25);
      // Something pressed before (a sub-tab, an open panel) can hide it. A fresh page decides; only what is missing there too is reported.
      if (!e) { if (q || !left) return { out, pressed, rest: [[view, params, kinds.slice(q)], ...views.slice(v + 1)] }; out.push([innerWidth, view + '/' + (params.tab || ''), 'press missed', kind.slice(0, 120)]); continue; }
      const name = nameOf(e); errors.length = 0; pressed++;
      if (e.tagName === 'SELECT') { e.selectedIndex = (e.selectedIndex + 1) % e.options.length; e.dispatchEvent(new Event('change', { bubbles: true })); }
      else if (/^(text|search|number|date|time|url|color|range)$/.test(e.type) || e.tagName === 'TEXTAREA') { e.value = { number: '3', date: '2027-02-11', time: '10:30', color: '#336699', range: e.max || '1' }[e.type] || 'x'; e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true })); }
      else e.click();
      await wait(12);
      const w = document.getElementById('nexus-ext-workspace'); const at = view + (params.tab || params.make ? '/' + (params.tab || 'customize-' + params.make) : '') + ' › ' + name;
      if (errors.length) out.push([innerWidth, at, 'press error', errors.join(' | ').slice(0, 300)]);
      if (!w && /Turn all Schoology changes off/.test(e.parentElement?.textContent || '')) { await back(); for (let n = 0; n < 60 && !document.getElementById('nexus-ext-workspace'); n++) await wait(25); continue; }      // what that switch is for
      if (!w) { out.push([innerWidth, at, 'press lost the screen', '']); return { out, pressed }; }
      if (/This screen could not be drawn/.test(root().textContent)) out.push([innerWidth, at, 'press error box', root().querySelector('.errorbox').textContent.slice(0, 200)]);
    }
  }
  return { out, pressed };
})"""
def walk(job):
    width, themes, views = job; c = CDP(tempfile.mkdtemp())
    try:
        s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s)
        c.send('Emulation.setDeviceMetricsOverride', {'width': width, 'height': 800, 'deviceScaleFactor': 1, 'mobile': False}, session=s)
        out, pressed, rest = [], 0, views
        for fresh in range(60):
            c.send('Page.navigate', {'url': 'http://127.0.0.1:%d/tests/visual.html?cal=1&grades=1&mode=redesigned&view=home&theme=nexus-light&fresh=%d' % (srv.server_port, fresh)}, session=s)
            for _ in range(60):
                time.sleep(.1)
                try:
                    if c.ev(s, "location.search.endsWith('fresh=%d') && !!document.getElementById('nexus-ext-workspace')?.shadowRoot.querySelector('main button')" % fresh): break
                except RuntimeError: pass
            r = c.send('Runtime.evaluate', {'expression': PRESS + '(%s)' % json.dumps(rest) if themes is None else JS + '(%s, %s)' % (json.dumps(views), json.dumps(themes)), 'awaitPromise': True, 'returnByValue': True}, s, timeout=180)
            if 'exceptionDetails' in r: return out + [[width, 'the walk itself', 'error', json.dumps(r['exceptionDetails'])[:400]]], pressed
            v = r['result']['value']
            if themes is not None: return v, 0
            out += v['out']; pressed += v['pressed']; rest = v.get('rest')
            if not rest: return out, pressed
        return out + [[width, 'the walk itself', 'gave up', json.dumps(rest)[:300]]], pressed
    finally: c.close()
import subprocess
from collections import Counter
def job(j):      # a process with a browser and a small server of its own: browsers are driven through numbered pipes, which one process cannot share out
    r = subprocess.run([sys.executable, '-I', os.path.abspath(__file__), '--job', json.dumps(j)], capture_output=True, text=True, timeout=200)
    try: return json.loads(r.stdout.splitlines()[-1])
    except Exception: return [[[j[0], 'the walk itself', 'error', (r.stdout + r.stderr)[-400:]]], 0]
if __name__ == '__main__' and '--job' in sys.argv:
    print(json.dumps(walk(json.loads(sys.argv[2]))), flush=True); leave(); os._exit(0)
if __name__ == '__main__':
    src = CDP(tempfile.mkdtemp()); s = src.attach(src.send('Target.createTarget', {'url': 'http://127.0.0.1:%d/tests/visual.html' % srv.server_port})['targetId']); time.sleep(1.5)
    themes = src.ev(s, "NexusThemes.allThemes([]).map(t=>t.id)"); src.close(); print(len(themes), 'themes,', len(VIEWS), 'screens', flush=True)
    draw = [(w, [''], VIEWS) for w in (1280, 760, 420)] + [(1280, themes[i::3], VIEWS) for i in range(3)]; PLAIN = [v for v in VIEWS if 'make' not in v[1]]; TOOLS = [['home', {'make': t}] for t in ('studio', 'colors', 'fonts', 'covers', 'backgrounds', 'motion', 'layout', 'cards', 'nav')]
    press = [(1280, None, PLAIN[i::5]) for i in range(5)] + [(1280, None, TOOLS[i::3]) for i in range(3)]
    if os.environ.get('DRAW'): press = []
    found, pressed = [], 0
    with ThreadPoolExecutor(int(os.environ.get('JOBS', 1))) as pool:
        for j, (out, n) in zip(press + draw, pool.map(job, press + draw)): found.extend(out); pressed += n; print(' ', 'pressed %d' % n if j[1] is None else 'drew %d at %d' % (len(j[1]) * len(j[2]), j[0]), 'findings', len(out), flush=True)
    json.dump(found, open(sys.argv[1] if len(sys.argv) > 1 else os.devnull, 'w'), indent=1)
    for (what, n) in Counter(f[2] for f in found).most_common(): print(n, what)
    print('RESULT: %d screens drawn, %d controls pressed, %d findings' % (sum(len(j[1]) * len(j[2]) for j in draw), pressed, len(found))); srv.shutdown(); sys.exit(1 if found else 0)
