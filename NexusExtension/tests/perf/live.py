#!/usr/bin/env python3
"""What the extension costs while it is simply open, in a real Chrome with the graphics chip on, one condition after the other with invented data.
Usage: tests/perf/live.py <package.zip or folder> <out.json> [part ...]     parts: themes pages courses hidden start slow grow films covers progress (default: all but films, covers and progress; run one part per call to stay short)
SHOW=1 uses a visible window; ONLY=popup,stained limits the themes. Figures: share of ONE core per kind of process, the Mac's whole graphics chip less what it did before, and frames. Only on a quiet Mac."""
import json, os, re, shutil, statistics, subprocess, sys, tempfile, time, zipfile
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.join(os.path.dirname(HERE), 'e2e'), HERE]
os.environ.setdefault('NEXUS_TEST_DEADLINE', '280')
import cdp, synth
SRC, OUT, PARTS = sys.argv[1], sys.argv[2], sys.argv[3:] or ['themes', 'pages', 'courses', 'hidden', 'start', 'slow', 'grow']
COURSES = int(os.environ.get('COURSES', 16 if PARTS == ['courses'] else 7)); SECS = float(os.environ.get('SECS', 6)); PORT = int(os.environ.get('NEXUS_E2E_PORT', 8477)); res = json.load(open(OUT)) if os.path.exists(OUT) else {}
def gpu():
    m = re.search(r'"Device Utilization %"=(\d+)', subprocess.run(['ioreg', '-r', '-c', 'IOAccelerator', '-d', '1'], capture_output=True, text=True).stdout); return int(m[1]) if m else 0
pkg = tempfile.mkdtemp()
if os.path.isdir(SRC): shutil.copytree(SRC, pkg, dirs_exist_ok=True, ignore=shutil.ignore_patterns('build', 'tests', 'docs', 'store'))
else: zipfile.ZipFile(SRC).extractall(pkg)
real = subprocess.Popen
drop = {'--disable-gpu'} | ({'--headless=new'} if os.environ.get('SHOW') else set())
subprocess.Popen = lambda a, **k: real([x for x in a if x not in drop], **k); c = cdp.CDP(tempfile.mkdtemp()); subprocess.Popen = real
srv = synth.Site(synth.build(courses=COURSES, top=1, depth=1, per_folder=3), latency=.01, port=PORT); base = 'https://test.schoology.com:%d' % PORT
W = "document.getElementById('nexus-ext-workspace').shadowRoot"
def note(k, v): res[k] = v; print('%-44s %s' % (k, json.dumps(v)), flush=True); json.dump(res, open(OUT, 'w'), indent=1)
def procs(): return {p['id']: (p['type'], p['cpuTime']) for p in c.send('SystemInfo.getProcessInfo')['processInfo']}
def cost(secs=None):
    secs = secs or SECS; a, t = procs(), time.time(); g = []
    while time.time() - t < secs: g.append(gpu()); time.sleep(.45)
    b, t = procs(), time.time() - t; load = {}
    for i, (k, v) in b.items(): load[k] = load.get(k, 0) + (v - a.get(i, (k, v))[1]) * 100 / t
    pick = lambda n: round(sum(v for k, v in load.items() if k.lower().startswith(n)), 1)
    return {'cpu': round(sum(load.values()), 1), 'page': pick('render'), 'graphics process': pick('gpu'), 'browser': pick('browser'), 'chip': round(statistics.median(g) - idle)}
FRAMES = """(async()=>{const d=[],long=[];const po=new PerformanceObserver(l=>long.push(...l.getEntries().map(e=>e.duration)));try{po.observe({entryTypes:['longtask']})}catch(e){}
 await new Promise(r=>{let a=performance.now(),n=0;const f=t=>{const b=performance.now();d.push(b-a);a=b;++n<180?requestAnimationFrame(f):r()};requestAnimationFrame(f)});po.disconnect();d.shift();d.sort((x,y)=>x-y);
 return {median:+d[d.length>>1].toFixed(1),p95:+d[Math.floor(d.length*.95)].toFixed(1),worst:+d[d.length-1].toFixed(1),'long tasks':long.length}})()"""
try:
    ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; sw = c.worker(ext); get = "chrome.storage.local.get('nx:settings').then(r=>r['nx:settings']||{})"
    def put(v): c.ev(sw, "%s.then(s=>chrome.storage.local.set({'nx:settings':{...s,...%s}})).then(()=>1)" % (get, json.dumps(v)))
    put({'onboarded': True, 'agreement': {'v': 1, 'at': int(time.time() * 1000)}, 'mode': 'redesigned', 'themeId': 'nexus-light', 'images': {'animate': 'never'}}); c.send('Target.detachFromTarget', {'sessionId': sw})
    app = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/popup.html' % ext, 'background': True})['targetId']); time.sleep(1); sw = app
    tab = c.send('Target.createTarget', {'url': base + '/home'})['targetId']; s = c.attach(tab); c.send('Page.enable', session=s); c.send('Performance.enable', session=s)
    c.send('Emulation.setDeviceMetricsOverride', {'width': 1470, 'height': 800, 'deviceScaleFactor': 2, 'mobile': False}, session=s)
    time.sleep(16); c.send('Target.activateTarget', {'targetId': tab})      # the first reading ends
    c.ev(app, "chrome.storage.local.get(null).then(async a=>{const id=chrome.runtime.id;window.stop;return 1})")
    def home(settle=3):
        c.send('Page.navigate', {'url': base + '/home'}, session=s); end = time.time() + 15
        while time.time() < end:
            try:
                if c.ev(s, "!!%s.querySelector('main h1')" % W): break
            except RuntimeError: pass
            time.sleep(.02)
        time.sleep(settle)
    def wear(theme, play='always'): put({'themeId': theme, 'images': {'animate': play}}); home()
    c.send('Page.navigate', {'url': 'about:blank'}, session=s); time.sleep(2); idle = statistics.median([gpu() for _ in range(8)]); load = os.getloadavg()[0]
    note('conditions ' + '+'.join(PARTS), {'load': round(load, 1), 'chip before': idle, 'chrome': c.send('Browser.getVersion')['product'], 'window': 'visible' if os.environ.get('SHOW') else 'headless'})
    counts = lambda: c.ev(s, "[%s.querySelectorAll('.ccard').length,[...%s.querySelectorAll('.ccard .cover')].filter(e=>{const r=e.getBoundingClientRect();return r.top<innerHeight&&r.bottom>0}).length].join(' cards, ')+' in sight'" % (W, W))
    if 'themes' in PARTS:
        for th, play in [('nexus-light', 'never'), ('neon-alley', 'always'), ('popup', 'never'), ('popup', 'always'), ('nocturne', 'always'), ('marbled', 'always'), ('overprint', 'always'), ('observatory', 'always'), ('stained', 'always')]:
            if os.environ.get('ONLY') and th not in os.environ['ONLY'].split(','): continue
            wear(th, play); v = cost(); v['frames ms'] = c.ev(s, FRAMES); v['cards'] = counts(); note('%s, %s' % (th, 'playing' if play == 'always' else 'still'), v)
    if 'pages' in PARTS:
        wear('popup'); c.ev(s, "scrollTo(0,1e5)"); time.sleep(1.5); note('popup, covers scrolled away', {**cost(), 'cards': counts()})
        for v in ('assignments', 'grades', 'calendar', 'settings'): c.ev(s, "scrollTo(0,0);location.hash='#nexus/%s'" % v); time.sleep(float(os.environ.get('SETTLE', 2))); note('popup, ' + v, cost(4))
        home(); note('Studio opens, ms', c.ev(s, """(async()=>{const r=document.getElementById('nexus-ext-rail').shadowRoot,b=[...r.querySelectorAll('button')].find(x=>/Customize/.test(x.textContent)),t=performance.now();b.click();
          while(!%s.querySelector('.stg .ccard')||!%s.querySelector('.mk .mkpick *'))await new Promise(z=>setTimeout(z,4));await new Promise(z=>requestAnimationFrame(()=>setTimeout(z)));return Math.round(performance.now()-t)})()""" % (W, W))); time.sleep(3)
        note('popup, Studio open on Themes', cost()); c.send('Input.dispatchMouseEvent', {'type': 'mouseMoved', 'x': 300, 'y': 600}, session=s)
        note('scrolling the themes, frames ms', c.ev(s, "(()=>{const e=%s.querySelector('.mkcards');let n=0;const i=setInterval(()=>{e.scrollTop+=30;if(++n>150)clearInterval(i)},16);return %s})()" % (W, FRAMES)))
        for t2 in ('covers', 'layout'): c.ev(s, "%s.querySelector('.mktabs [data-tab=%s]').click()" % (W, t2)); time.sleep(3); note('popup, Studio open on ' + t2, cost())
        c.ev(s, "[...%s.querySelectorAll('.mkhead button')].find(b=>b.textContent==='Cancel').click()" % W)
    if 'films' in PARTS:      # the painted covers a new student has. Once their frames no longer fit in Chrome's store this triples: COURSES=16
        wear('nexus-light'); time.sleep(8); v = cost(); v['cards'] = counts(); note('painted covers, %d courses' % COURSES, v)
    if 'progress' in PARTS:      # a tick with its ring and its paper, and that nothing of it runs on afterwards
        put({'dashboard': {'progress': {'ring': 'full', 'confetti': True, 'span': 'month', 'classes': False}}}); wear('nexus-light', 'never'); note('Home at rest', cost())
        note('one tick, frames ms', c.ev(s, "(()=>{%s.querySelector('aside.todo .grps .tick').click();return %s})()" % (W, FRAMES))); time.sleep(3)
        note('three seconds after the tick', cost()); note('canvases left', c.ev(s, "%s.querySelectorAll('canvas.nxpaper').length" % W))
    if 'covers' in PARTS:      # what the picture gallery adds, with the pointer away from it and on it
        at = lambda x, y: c.send('Input.dispatchMouseEvent', {'type': 'mouseMoved', 'x': x, 'y': y}, session=s); tab = lambda n: (c.ev(s, "%s.querySelector('.mktabs [data-tab=%s]').click()" % (W, n)), time.sleep(2))
        wear('popup'); at(700, 20); note('popup, no drawer', cost()); c.ev(s, "[...document.getElementById('nexus-ext-rail').shadowRoot.querySelectorAll('button')].find(x=>/Customize/.test(x.textContent)).click()"); time.sleep(3)
        note('Themes, just opened', cost()); note('Themes, pointer away', cost()); tab('covers'); note('Covers, pointer away', cost()); at(330, 640); time.sleep(.6); note('Covers, pointed at', cost()); at(700, 20)
    if 'courses' in PARTS:
        c.send('Emulation.setDeviceMetricsOverride', {'width': 1470, 'height': 1600, 'deviceScaleFactor': 2, 'mobile': False}, session=s); keep = c.ev(app, "chrome.storage.local.get('courses').then(r=>r.courses)")
        for n in (4, 8, 16): c.ev(app, "chrome.storage.local.set({courses:%s}).then(()=>1)" % json.dumps(keep[:n])); wear('popup'); note('popup, %d courses' % n, {**cost(), 'cards': counts()})
    if 'hidden' in PARTS:
        wear('popup'); other = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; c.send('Target.activateTarget', {'targetId': other}); time.sleep(3); note('popup in a hidden tab', {**cost(10), 'hidden': c.ev(s, 'document.hidden')})
        c.send('Target.closeTarget', {'targetId': other}); c.send('Target.activateTarget', {'targetId': tab})
        put({'images': {'animate': 'never'}}); home(); c.events.clear(); c.send('Network.enable', session=s); a = next(m['value'] for m in c.send('Performance.getMetrics', session=s)['metrics'] if m['name'] == 'LayoutCount')
        note('still and untouched for 20 s', {**cost(20), 'layouts': next(m['value'] for m in c.send('Performance.getMetrics', session=s)['metrics'] if m['name'] == 'LayoutCount') - a, 'requests': sum(e.get('method') == 'Network.requestWillBeSent' for e in c.events)})
    if 'start' in PARTS:
        for th, play in (('nexus-light', 'never'), ('neon-alley', 'always'), ('popup', 'always'), ('nocturne', 'always')):
            put({'themeId': th, 'images': {'animate': play}}); xs = []; time.sleep(.5)
            for _ in range(5):
                t = time.time(); home(0); xs.append((time.time() - t) * 1000); time.sleep(.8)
            nav = c.ev(s, """(async()=>{const o={};for(const v of ['courses','assignments','calendar','grades','settings','home']){const t=performance.now();location.hash='#nexus/'+v;await new Promise(z=>requestAnimationFrame(()=>setTimeout(z)));o[v]=Math.round(performance.now()-t);await new Promise(z=>setTimeout(z,500))}return o})()""")
            note('%s: Home drawn, ms; then pages, ms' % th, [round(statistics.median(xs)), nav])
    if 'slow' in PARTS:
        for rate in (4, 6):
            for th in ('neon-alley', 'popup', 'nocturne'):
                c.send('Emulation.setCPUThrottlingRate', {'rate': 1}, session=s); wear(th); c.send('Emulation.setCPUThrottlingRate', {'rate': rate}, session=s); time.sleep(3); note('page slowed %d times, %s' % (rate, th), {**cost(4), 'frames ms': c.ev(s, FRAMES)})
        c.send('Emulation.setCPUThrottlingRate', {'rate': 1}, session=s)
    if 'grow' in PARTS:
        wear('popup'); fp = lambda i: (lambda m: round(float(m[1]) * {'KB': 1 / 1024, 'MB': 1, 'GB': 1024}[m[2]]) if m else 0)(re.search(r'phys_footprint:\s*([\d.]+) (KB|MB|GB)', subprocess.run(['footprint', '-p', str(i)], capture_output=True, text=True).stdout))
        def mem():
            c.send('HeapProfiler.collectGarbage', session=s); ps = c.send('SystemInfo.getProcessInfo')['processInfo']; r = [fp(p['id']) for p in ps if p['type'] == 'renderer']; d = c.send('Memory.getDOMCounters', session=s)
            return {'script MB': round(next(m['value'] for m in c.send('Performance.getMetrics', session=s)['metrics'] if m['name'] == 'JSHeapUsedSize') / 1048576, 1), 'page process MB': max(r), 'graphics process MB': sum(fp(p['id']) for p in ps if p['type'].lower().startswith('gpu')), 'nodes': d['nodes'], 'listeners': d['jsEventListeners']}
        note('memory, 1st minute', mem()); themes = ['nocturne', 'marbled', 'observatory', 'stained', 'overprint', 'neon-alley', 'popup']
        for r in range(int(os.environ.get('ROUNDS', 6))):
            for v in ('courses', 'assignments', 'calendar', 'grades', 'search', 'library', 'settings', 'home'): c.ev(s, "location.hash='#nexus/%s'" % v); time.sleep(.25)
            put({'themeId': themes[r % 7]}); time.sleep(1.2)
            if r in (6, 13, 20): note('memory, after %d screens and %d themes' % ((r + 1) * 8, r + 1), mem())
        time.sleep(2); note('memory at the end', mem())
finally: c.close(); srv.stop()
