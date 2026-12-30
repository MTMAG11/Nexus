#!/usr/bin/env python3
"""Performance baselines on invented data, the same way each time: python3 -I scripts/perf-baseline.py extension|desk|mobile [out.json]
extension  the packaged build in a real, hidden Chrome with the graphics chip on: start, search, scrolling, idle and background work, memory, storage
desk       the Release build on a throwaway folder with 400 invented assignments: start, memory, idle work with the window open and with it closed
scrolling  only the extension's scrolling
soak       eight tabs of the extension, used without a pause for MINUTES (10): what stays in memory, what hidden tabs and the graphics process take
mobile     the last simulator build with the invented student: start, memory, idle work on Today and in the background
Processor time is the share of ONE core, taken from the system's own counters over a fixed time. Run it with nothing else working on the Mac: the
load is printed with the result, and above 5 it says that the numbers are not to be used. A simulator is not a phone: compare it only with itself."""
import json, os, platform, re, shutil, sqlite3, statistics, struct, subprocess, sys, tempfile, time, zipfile
sys.dont_write_bytecode = True
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WHAT = sys.argv[1]; OUT = sys.argv[2] if len(sys.argv) > 2 else ''
sh = lambda *a: subprocess.run(a, capture_output=True, text=True).stdout
version = json.load(open(REPO + '/version.json')); load0 = os.getloadavg()[0]
med = lambda xs: round(statistics.median(xs), 1)
class Results(dict):
    def __setitem__(self, k, v): super().__setitem__(k, v); print('%-55s %s' % (k, v), flush=True)
res = Results()

def cpu(pid):      # seconds of processor time so far
    t = sh('ps', '-o', 'time=', '-p', str(pid)).strip()
    return sum(float(x) * 60 ** i for i, x in enumerate(reversed(t.replace('-', ':').split(':')))) if t else 0.0
def footprint(pid):      # the figure Activity Monitor shows
    m = re.search(r'phys_footprint:\s*([\d.]+) (KB|MB|GB)', sh('footprint', '-p', str(pid))) or re.search(r'Footprint: ([\d.]+) (KB|MB|GB)', sh('footprint', '-p', str(pid)))
    return round(float(m[1]) * {'KB': 1 / 1024, 'MB': 1, 'GB': 1024}[m[2]], 1) if m else None
def busy(pid, seconds=15):
    a = cpu(pid); time.sleep(seconds); return round((cpu(pid) - a) / seconds * 100, 1)
def gpu(seconds=6):      # the whole Mac's graphics chip, so only meaningful on a quiet Mac
    xs = []
    for _ in range(seconds):
        m = re.search(r'"Device Utilization %"=(\d+)', sh('ioreg', '-r', '-c', 'IOAccelerator', '-d', '1')); xs.append(int(m[1]) if m else 0); time.sleep(1)
    return med(xs)

def extension():
    sys.path[:0] = [REPO + '/NexusExtension/tests/e2e', REPO + '/NexusExtension/tests/perf']
    import cdp, synth
    pkg = tempfile.mkdtemp(); zipfile.ZipFile(REPO + '/NexusExtension/build/nexus-extension-%s.zip' % version['extension']['public']).extractall(pkg)
    srv = synth.Site(synth.build(courses=7, top=2, depth=2, per_folder=4), latency=.02, port=8477); base = 'https://test.schoology.com:8477'
    real = subprocess.Popen; subprocess.Popen = lambda a, **k: real([x for x in a if x != '--disable-gpu'], **k); c = cdp.CDP(tempfile.mkdtemp()); subprocess.Popen = real
    try:
        ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; time.sleep(1.5)
        workers = lambda: [t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url']]
        sw = c.attach(workers()[0]['targetId'])
        put = lambda v: c.ev(app, "chrome.storage.local.get('nx:settings').then(r=>chrome.storage.local.set({'nx:settings':{...(r['nx:settings']||{}),...%s}})).then(()=>1)" % json.dumps(v))
        c.ev(sw, "chrome.storage.local.set({'nx:settings':{onboarded:true,agreement:{v:1,at:Date.now()},mode:'redesigned',themeId:'nexus-light'}}).then(()=>1)")
        c.send('Target.detachFromTarget', {'sessionId': sw})
        page = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; s = c.attach(page); c.send('Page.enable', session=s); c.send('Performance.enable', session=s)
        app = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % ext, 'background': True})['targetId'])
        def drawn(url, js, limit=20):
            c.send('Page.navigate', {'url': url}, session=s); end = time.time() + limit
            while time.time() < end:
                try:
                    v = c.ev(s, js)
                    if v: return v
                except RuntimeError: pass
                time.sleep(.01)
            raise SystemExit('never drew: ' + url)
        W = "document.getElementById('nexus-ext-workspace')?.shadowRoot.querySelector('main h1')"
        t = time.time(); drawn(base + '/home', '!!(%s)' % W)
        for name, js in (('new student: 7 course cards after, s', "(r.courses||[]).length>=7"), ('new student: everything due soon after, s', "!!r.lastSync&&!(r.sync&&r.sync.running)"), ('new student: every folder read, in the background, s', "!!r['nx:index']&&r['nx:index'].status==='done'")):
            while time.time() - t < 150 and not c.ev(app, "chrome.storage.local.get(['sync','courses','lastSync','nx:index']).then(r=>%s)" % js): time.sleep(.2)
            res[name] = round(time.time() - t, 1) if time.time() - t < 150 else 'not within 150'
        time.sleep(6)
        res['assignments read'] = c.ev(app, "chrome.storage.local.get('items').then(r=>Object.keys(r.items||{}).length)")
        opens = []
        for _ in range(9): opens.append(drawn(base + '/home', "%s ? performance.now() : 0" % W))
        res['workspace drawn after opening a page, ms'] = med(opens[2:])
        heap = lambda: (c.send('HeapProfiler.collectGarbage', session=s), next(m['value'] for m in c.send('Performance.getMetrics', session=s)['metrics'] if m['name'] == 'JSHeapUsedSize'))[1] / 1048576
        time.sleep(2); res['page JavaScript memory (site and Nexus), MB'] = round(heap(), 1)
        def cost(seconds=12):
            f = lambda: {p['id']: (p['type'], p['cpuTime']) for p in c.send('SystemInfo.getProcessInfo')['processInfo']}
            a = f(); time.sleep(seconds); b = f(); out = {}
            for i, (k, v) in b.items(): out[k] = out.get(k, 0) + v - a.get(i, (k, 0))[1]
            return {k: round(v / seconds * 100, 1) for k, v in out.items() if k in ('renderer', 'GPU', 'browser')}
        time.sleep(3); res['idle, still theme: % of a core'] = cost()
        put({'themeId': 'neon-alley'}); time.sleep(4); res['idle, picture theme: % of a core'] = cost()
        b = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; time.sleep(10); res['tab hidden: % of a core'] = cost(); c.send('Target.closeTarget', {'targetId': b}); c.send('Target.activateTarget', {'targetId': page}); time.sleep(1)
        c.ev(s, "location.hash='#nexus/assignments'"); time.sleep(1)
        c.ev(s, "location.hash='#nexus/search'"); time.sleep(1)
        S = "(async()=>{const r=document.getElementById('nexus-ext-workspace').shadowRoot,out=[];for(const q of ['e','es','unit','lab','read','zzz','quiz','a']){const i=r.querySelector('main input[type=search]');const t=performance.now();i.value=q;i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new Event('change',{bubbles:true}));await new Promise(z=>requestAnimationFrame(()=>setTimeout(z)));out.push(performance.now()-t);await new Promise(z=>setTimeout(z,350))}return JSON.stringify(out)})()"
        xs = json.loads(c.ev(s, S)); res['search, typed to next frame, ms'] = [med(xs), round(max(xs), 1)]
        # leaks: forty visits to every screen must not leave memory behind
        ROUND = "(async()=>{for(let i=0;i<%d;i++){location.hash='#nexus/'+['home','courses','assignments','calendar','grades','search','library','settings'][i%%8];await new Promise(z=>setTimeout(z,40))}location.hash='#nexus/home';await new Promise(z=>setTimeout(z,500));return 1})()"
        c.ev(s, ROUND % 80); a = heap(); [c.ev(s, ROUND % 80) for _ in range(4)]; res['memory left after 320 screen changes, MB'] = round(heap() - a, 2)
        res['stored, KB'] = round(c.ev(app, 'chrome.storage.local.getBytesInUse(null)') / 1024)
        c.send('Target.closeTarget', {'targetId': page}); t = time.time()
        while time.time() - t < 45 and workers(): time.sleep(1)
        res['background worker asleep after, s'] = round(time.time() - t) if not workers() else 'STILL AWAKE after 45'
    finally: c.close(); srv.stop()

    scrolling()
def scrolling():
    sys.path[:0] = [REPO + '/NexusExtension/tests/e2e']
    # A hidden Chrome draws ten frames a second whatever the page is. Without its limits the time between frames is what one costs; 16.7 ms is the budget at
    # 60 a second. An empty page beside it shows what the browser itself takes.
    import cdp, functools, http.server, threading
    H = type('H', (http.server.SimpleHTTPRequestHandler,), {'log_message': lambda *a: None}); srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(H, directory=REPO + '/NexusExtension')); threading.Thread(target=srv.serve_forever, daemon=True).start()
    real = subprocess.Popen; subprocess.Popen = lambda a, **k: real([x for x in a if x != '--disable-gpu'], **k); c = cdp.CDP(tempfile.mkdtemp(), ['--disable-gpu-vsync', '--disable-frame-rate-limit']); subprocess.Popen = real
    FR = "new Promise(r=>{const g=[];let p=0;const e=document.scrollingElement;const H=e.scrollHeight-innerHeight;let n=0;const f=(t)=>{if(p)g.push(t-p);p=t;e.scrollTop=(Math.sin(n++/40)+1)/2*H;n<240?requestAnimationFrame(f):r(JSON.stringify(g))};requestAnimationFrame(f)})"
    try:
        s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s); page = 'http://127.0.0.1:%d/tests/visual.html?cal=1&grades=1&mode=redesigned&view=%%s&theme=%%s' % srv.server_port
        for name, url in (('an empty page', 'data:text/html,<div style="height:3000px">'), ('Home, still theme', page % ('home', 'nexus-light')), ('Home, picture theme', page % ('home', 'neon-alley')), ('the 48 themes in Settings', page % ('settings', 'neon-alley'))):
            c.send('Page.navigate', {'url': url}, session=s); time.sleep(3); g = sorted(json.loads(c.ev(s, FR))); res['one frame while scrolling %s: middle, 95 %%, ms' % name] = [med(g), round(g[int(len(g) * .95)], 1)]
    finally: c.close(); srv.shutdown()

def soak():
    sys.path[:0] = [REPO + '/NexusExtension/tests/e2e', REPO + '/NexusExtension/tests/perf']
    import cdp, synth
    pkg = tempfile.mkdtemp(); zipfile.ZipFile(REPO + '/NexusExtension/build/nexus-extension-%s.zip' % version['extension']['public']).extractall(pkg); minutes = float(os.environ.get('MINUTES', 10)); os.environ['NEXUS_TEST_DEADLINE'] = str(int(minutes * 60 + 600))
    srv = synth.Site(synth.build(courses=7, top=2, depth=2, per_folder=4), latency=.01, port=8478); base = 'https://test.schoology.com:8478'
    real = subprocess.Popen; subprocess.Popen = lambda a, **k: real([x for x in a if x != '--disable-gpu'], **k); c = cdp.CDP(tempfile.mkdtemp()); subprocess.Popen = real
    try:
        ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; time.sleep(1.5); sw = c.attach(next(t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url'])['targetId'])
        c.ev(sw, "chrome.storage.local.set({'nx:settings':{onboarded:true,agreement:{v:1,at:Date.now()},mode:'redesigned',themeId:'neon-alley'}}).then(()=>1)"); c.send('Target.detachFromTarget', {'sessionId': sw})
        tabs, front = [], {}
        def visit(s): c.send('Target.activateTarget', {'targetId': front[s]}); c.ev(s, VISIT)      # a hidden tab's timers are slowed by Chrome
        for i in range(8):
            g = c.send('Target.createTarget', {'url': base + '/home'})['targetId']; s = c.attach(g); c.send('Performance.enable', session=s); tabs.append(s); front[s] = g; time.sleep(1)
        time.sleep(25)      # the first reading
        VISIT = "(async()=>{for(const v of ['home','courses','assignments','calendar','grades','search','library','settings']){location.hash='#nexus/'+v;await new Promise(z=>setTimeout(z,60))}location.hash='#nexus/home';return 1})()"
        def heap(s): c.send('HeapProfiler.collectGarbage', session=s); return next(m['value'] for m in c.send('Performance.getMetrics', session=s)['metrics'] if m['name'] == 'JSHeapUsedSize') / 1048576
        def procs(): return {p['id']: (p['type'], p['cpuTime']) for p in c.send('SystemInfo.getProcessInfo')['processInfo']}
        def sample(name):
            hs = [heap(s) for s in tabs]; time.sleep(2); a = procs(); time.sleep(10); b = procs(); size, load = {}, {}
            for i, (k, v) in b.items(): size[k] = size.get(k, 0) + (footprint(i) or 0); load[k] = load.get(k, 0) + (v - a.get(i, (k, v))[1]) * 10
            res[name] = {'page memory, 8 tabs, MB': round(sum(hs), 1), 'processes, MB': {k: round(v) for k, v in size.items() if k in ('renderer', 'GPU', 'browser')}, 'at rest, % of a core': {k: round(v, 1) for k, v in load.items() if k in ('renderer', 'GPU', 'browser')}}
        n = 0; [visit(s) for s in tabs]; sample('after the first round'); d = [c.send('Memory.getDOMCounters', session=s) for s in tabs]; res['elements and listeners at first, 8 tabs'] = [sum(x[k] for x in d) for k in ('documents', 'nodes', 'jsEventListeners')]; end = time.time() + minutes * 60; part = time.time() + minutes * 20
        while time.time() < end:
            for i, s in enumerate(tabs):
                visit(s); n += 8
                if (n // 8) % 8 == i: c.send('Page.navigate', {'url': base + '/home'}, session=s); time.sleep(.6)
            if time.time() > part and part: sample('after %d screens' % n); part = time.time() + minutes * 20 if end - time.time() > minutes * 25 else 0
        sample('after %d screens' % n); d = [c.send('Memory.getDOMCounters', session=s) for s in tabs]; res['elements and listeners held, 8 tabs'] = [sum(x[k] for x in d) for k in ('documents', 'nodes', 'jsEventListeners')]
        for s in tabs: c.send('Memory.simulatePressureNotification', {'level': 'critical'}, session=s)      # what Chrome keeps only because there is room goes now
        time.sleep(5); sample('the same, asked by the system to give memory back')
    finally: c.close(); srv.stop()

def desk():
    app = REPO + '/NexusDesk/build/DerivedData/Build/Products/Release/Nexus Desk.app'; binary = app + '/Contents/MacOS/Nexus Desk'; home = tempfile.mkdtemp(prefix='nexus-perf-')
    pids = lambda: [int(x) for x in sh('pgrep', '-f', binary).split()]
    if pids(): raise SystemExit('A test copy is already running.')
    day = lambda i: time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + (i % 60 - 20) * 86400))
    items = [{'schoologyId': str(5000 + i), 'title': 'Invented task %d' % i, 'courseName': 'Course %d' % (i % 7), 'courseId': str(100 + i % 7), 'due': day(i), 'description': 'Read the pages and answer. ' * 8, 'url': 'https://test.schoology.com/assignment/%d' % (5000 + i), 'kind': 'assignment', 'host': 'test.schoology.com'} for i in range(400)]
    msg = json.dumps({'type': 'import', 'payload': {'format': 'nexusdesk-import', 'formatVersion': 1, 'parserVersion': '1.5.0', 'complete': True, 'warnings': [], 'courses': [], 'assignments': items}}).encode()
    key = re.search(r'extensionID = "([a-p]{32})"', open(REPO + '/Shared/Sources/NexusCore/Sync/BridgeHost.swift').read())[1]; env = dict(os.environ, NEXUSDESK_HOME=home)
    def start():
        t = time.time(); subprocess.run(['open', '-n', '-g', '--env', 'NEXUSDESK_HOME=' + home, app], check=True)
        while not pids(): time.sleep(.02)
        p = pids()[0]
        while True:      # started: a window is there and the processor has come to rest for half a second
            a = cpu(p); time.sleep(.25)
            if cpu(p) - a < .02 and os.path.exists(home + '/nexus.sqlite'): return p, time.time() - t - .25
            if time.time() - t > 40: return p, 40
    def stop(p):
        os.kill(p, 15)
        while pids(): time.sleep(.1)
    try:
        p, _ = start()
        r = subprocess.run([app + '/Contents/Helpers/nexus-bridge', 'chrome-extension://%s/' % key], input=struct.pack('<I', len(msg)) + msg, capture_output=True, env=env); reply = json.loads(r.stdout[4:]); t = time.time()
        count = lambda: sqlite3.connect('file:%s/nexus.sqlite?mode=ro' % home, uri=True).execute("select count(*) from records where kind='assignment'").fetchone()[0]
        while time.time() - t < 30 and count() < 400: time.sleep(.1)
        res['import of 400 assignments, s'] = round(time.time() - t, 1) if count() >= 400 else 'NOT TAKEN IN: ' + json.dumps(reply)[:200]
        time.sleep(3); stop(p); starts = []
        for i in range(4): p, s = start(); starts.append(s); (stop(p) if i < 3 else None)
        res['start until at rest, s'] = med(starts); time.sleep(5); res['memory, MB'] = footprint(p); res['idle, window open: % of a core'] = busy(p, 20)
        res['wakeups per second, idle'] = wake(p)
        on = gpu(); stop(p); time.sleep(2); res['graphics chip of the whole Mac, with and without Desk, %'] = [on, gpu()]
        res['data folder, KB'] = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(home) for f in fs) // 1024
    finally:
        for p in pids(): os.kill(p, 15)
        shutil.rmtree(home, ignore_errors=True)
def wake(pid, seconds=10):
    out = sh('top', '-l', '2', '-s', str(seconds), '-pid', str(pid), '-stats', 'pid,idlew').strip().splitlines(); n = [int(re.sub(r'\D', '', l.split()[1]) or 0) for l in out if re.match(rf'\s*{pid}\W', l)]      # top counts from the start of the program
    return round((n[-1] - n[0]) / seconds, 1) if len(n) > 1 else None

def mobile():
    name, ident = os.environ.get('DEVICE', 'iPhone 18 Pro'), 'com.nexusdesk.mobile'; app = REPO + '/NexusMobile/DD/Build/Products/Debug-iphonesimulator/NexusMobile.app'
    if not os.path.exists(app): app = next((os.path.join(d, x) for d, xs, _ in os.walk(REPO + '/NexusMobile/DD/Build/Products') for x in xs if x == 'NexusMobile.app' or x == 'Nexus Mobile.app'), None)
    if not app: raise SystemExit('Build it first: make mobile-test')
    dev = next(d for l in json.loads(sh('xcrun', 'simctl', 'list', 'devices', 'available', '-j'))['devices'].values() for d in l if d['name'] == name); u = dev['udid']; mine = dev['state'] != 'Booted'
    if mine: sh('xcrun', 'simctl', 'boot', u); sh('xcrun', 'simctl', 'bootstatus', u, '-b'); time.sleep(25)
    try:
        sh('xcrun', 'simctl', 'install', u, app); starts = []
        for i in range(6):
            sh('xcrun', 'simctl', 'terminate', u, ident); time.sleep(1); t = time.time()
            pid = int(sh('xcrun', 'simctl', 'launch', u, ident, '-reset', '-sample', 'busy', '-zone', 'America/Los_Angeles', '-now', '2026-12-16T18:20:00Z').split(':')[1])
            while True:
                a = cpu(pid); time.sleep(.25)
                if cpu(pid) - a < .02 or time.time() - t > 30: break
            starts.append(time.time() - t - .25)
        res['start until at rest, s'] = med(starts[1:]); time.sleep(8); res['memory on Today, MB'] = footprint(pid); res['idle on Today: % of a core'] = busy(pid)
        res['wakeups per second, idle'] = wake(pid)
        sh('xcrun', 'simctl', 'launch', u, 'com.apple.Preferences'); time.sleep(8); res['in the background: % of a core'] = busy(pid); res['memory in the background, MB'] = footprint(pid)
        res['app size, MB'] = round(sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(app) for f in fs) / 1048576, 1)
    finally:
        sh('xcrun', 'simctl', 'terminate', u, ident)
        if mine: sh('xcrun', 'simctl', 'shutdown', u)

{'extension': extension, 'desk': desk, 'mobile': mobile, 'scrolling': scrolling, 'soak': soak}[WHAT]()
load = [round(load0, 1), round(os.getloadavg()[0], 1)]
out = {'product': WHAT, 'version': version['extension']['public'] if WHAT in ('extension', 'scrolling', 'soak') else sh(sys.executable, '-I', REPO + '/scripts/version.py', 'get', WHAT).strip(), 'commit': sh('git', '-C', REPO, 'rev-parse', '--short', 'HEAD').strip(),
       'mac': sh('sysctl', '-n', 'machdep.cpu.brand_string').strip() + ', macOS ' + platform.mac_ver()[0], 'load before and after': load, 'usable': load[0] < 5, 'results': res}
print('load %s%s' % (load, '' if load[0] < 5 else '   THE MAC WAS BUSY: do not use these numbers'))
if OUT: json.dump(out, open(OUT, 'w'), indent=1)
