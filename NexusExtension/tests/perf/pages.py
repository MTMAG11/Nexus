#!/usr/bin/env python3
"""What Nexus adds to Schoology's own pages, on a slow computer and with several tabs: python3 -I tests/perf/pages.py <package folder or zip> [out.json]
Each page is opened five times with the processor slowed six times (about a school Chromebook), with Nexus and without it: work of the page's main thread until
two seconds after loading, in ms of that slow computer; script memory after a clean-up; and the memory of all page processes with eight tabs open. The site and the student are invented
and the same for every version, so two packages can be compared."""
import json, os, re, shutil, statistics, subprocess, sys, tempfile, time, zipfile
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, '..', 'e2e')]
import synth
from cdp import CDP
SRC = os.path.abspath(sys.argv[1]); OUT = next((a for a in sys.argv[2:] if not a.startswith('-')), ''); SLOW = 6; PORT = int(os.environ.get('NEXUS_E2E_PORT', '8471')); BASE = 'https://test.schoology.com:%d' % PORT
pkg = tempfile.mkdtemp()
if SRC.endswith('.zip'): zipfile.ZipFile(SRC).extractall(pkg); pkg = pkg if os.path.exists(pkg + '/manifest.json') else next(os.path.join(pkg, d) for d in os.listdir(pkg) if os.path.exists(os.path.join(pkg, d, 'manifest.json')))
else: shutil.rmtree(pkg); shutil.copytree(SRC, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
site = synth.build(courses=7, top=3, depth=3, per_folder=6); srv = synth.Site(site, latency=0, jitter=0, port=PORT)
cid = site['courses'][0]['id']; aid = next(iter(site['assignments']))
HEAD = '<html><head><style>body{font:14px Arial;color:#333;background:#fff;margin:0}.wrap{background:#fff;border:1px solid #ddd}.row{border-bottom:1px solid #e5e5e5;padding:6px}.sub{color:#777;background:#f6f6f6}a{color:#0677ba}.btn{background:#eee;color:#222;border:1px solid #ccc}</style></head><body><div id="header" style="background:#2b5d9b;color:#fff;padding:12px"><a class="profile" href="/user/12345/info">Alex Student</a></div><div id="body"><div id="main-inner">'
srv.extra = {'/course/%s/updates' % cid: HEAD + ''.join('<div class="wrap"><div class="row"><span><b>Post %d</b></span><div class="sub"><p>Some <a href="/x">words</a> to <em>read</em></p><p>and more of <span>them</span></p></div><button class="btn"><span>Like</span></button></div></div>' % i for i in range(700)) + '</div></div></body></html>',
             '/calendar': HEAD + '<h2>Calendar</h2></div></div></body></html>'}
PAGES = [('home, the workspace', '/home'), ('an assignment', '/assignment/' + aid), ('a small page', '/calendar'), ('a long course feed (7,000 elements)', '/course/%s/updates' % cid)]
PAGES = [x for x in PAGES if all(a[7:] in x[0] for a in sys.argv if a.startswith('--page='))]      # --page=feed: that one only, without the tabs
sh = lambda *a: subprocess.run(a, capture_output=True, text=True).stdout
med = lambda xs: round(statistics.median(xs), 1)
def footprint(pids):
    n = 0
    for p in pids:
        m = re.search(r'Footprint: ([\d.]+) (KB|MB|GB)', sh('footprint', '-p', str(p))) or re.search(r'phys_footprint:\s*([\d.]+) (KB|MB|GB)', sh('footprint', '-p', str(p)))
        if m: n += float(m[1]) * {'KB': 1 / 1024, 'MB': 1, 'GB': 1024}[m[2]]
    return round(n, 1)
def trace(c, url):
    """Where the time of one page goes, by kind and by file."""
    t = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; s = c.attach(t); c.send('Page.enable', session=s); c.send('Emulation.setCPUThrottlingRate', {'rate': SLOW}, session=s); c.events.clear()
    c.send('Tracing.start', {'categories': 'devtools.timeline,v8,disabled-by-default-v8.compile', 'transferMode': 'ReportEvents'}, session=s); c.send('Page.navigate', {'url': url}, session=s); time.sleep(3); c.send('Tracing.end', session=s)
    end = time.time() + 20
    while time.time() < end and not any(e.get('method') == 'Tracing.tracingComplete' for e in c.events):
        m = c.read(1)
        if m: c.events.append(m)
    ev = [x for e in c.events if e.get('method') == 'Tracing.dataCollected' for x in e['params']['value'] if x.get('dur')]; out = {}
    for x in ev:
        d = x.get('args', {}).get('data') or {}; u = d.get('url') or d.get('fileName') or ''
        k = x['name'] + (' ' + u.split('/')[-1] if 'chrome-extension' in u and x['name'] in ('EvaluateScript', 'FunctionCall') else '')
        a = out.setdefault(k, [0, 0]); a[0] += x['dur'] / 1000; a[1] += 1
    c.send('Target.closeTarget', {'targetId': t}); return sorted(((round(v[0], 1), v[1], k) for k, v in out.items()), reverse=True)
def measure(with_nexus):
    c = CDP(tempfile.mkdtemp()); out = {}
    try:
        if with_nexus:
            ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; s = c.worker(ext)
            now = int(time.time() * 1000); near = [a for v in site['calendar'].values() for a in v]
            items = {a['id']: {'schoologyId': a['id'], 'title': a['title'], 'courseId': a['course'], 'courseName': 'Course %d' % (int(a['course']) - 7099), 'due': time.strftime('%Y-%m-%dT%H:%M', time.localtime(a['due'])), 'description': 'Read the pages and answer. ' * 6, 'url': BASE + '/assignment/' + a['id'], 'kind': 'assignment', 'seenAt': now, 'fetchedAt': now} for a in site['assignments'].values()}
            seed = {'items': items, 'courses': [{'id': x['id'], 'name': x['name'], 'section': x['section']} for x in site['courses']], 'origin': BASE, 'nx:scope': 'test.schoology.com:%d|12345' % PORT, 'lastSync': {'at': now, 'status': 'done', 'mode': 'quick', 'new': 0, 'changed': 0, 'unchanged': 0}, 'autoAt': now,
                    'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': 'midnight'}}
            c.ev(s, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(seed)); c.send('Target.detachFromTarget', {'sessionId': s})
        if '--trace' in sys.argv:
            for name, path in PAGES[2:] + PAGES[:1]: print(name); [print('  %7.1f ms %5d x %s' % r) for r in trace(c, BASE + path)[:26]]
            return out
        for name, path in PAGES:
            rows = []
            for i in range(6):
                t = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; s = c.attach(t); c.send('Page.enable', session=s); c.send('Performance.enable', session=s); c.send('Emulation.setCPUThrottlingRate', {'rate': SLOW}, session=s)
                c.send('Page.navigate', {'url': BASE + path}, session=s); time.sleep(2.6 if with_nexus else 1.2)
                m = {x['name']: x['value'] for x in c.send('Performance.getMetrics', session=s)['metrics']}
                ok = c.ev(s, "[...document.querySelectorAll('[id^=nexus-ext]')].map(x=>x.id).join()+'|'+document.querySelectorAll('[data-nx-bg],[data-nx-fg],[data-nx-bd]').length")
                c.send('HeapProfiler.collectGarbage', session=s); heap = {x['name']: x['value'] for x in c.send('Performance.getMetrics', session=s)['metrics']}['JSHeapUsedSize'] / 1048576
                if i: rows.append((m['TaskDuration'] * 1000, m['ScriptDuration'] * 1000, (m['RecalcStyleDuration'] + m['LayoutDuration']) * 1000, heap))
                c.send('Target.closeTarget', {'targetId': t})
            out[name] = dict(zip(('work, ms', 'of it scripts', 'of it styles and layout', 'script memory, MB'), (med(x) for x in zip(*rows))), drawn=ok); print('%-9s %-38s %s' % ('Nexus' if with_nexus else 'without', name, out[name]), flush=True)
        if any(a.startswith('--page=') for a in sys.argv): return out
        for i in range(8): c.send('Target.createTarget', {'url': BASE + PAGES[1 + i % 3][1]}); time.sleep(.4)
        time.sleep(8); procs = [p for p in c.send('SystemInfo.getProcessInfo')['processInfo'] if p['type'] == 'renderer']
        out['eight tabs, all page processes, MB'] = footprint([p['id'] for p in procs]); print('%-9s eight tabs: %s MB in %d processes' % ('Nexus' if with_nexus else 'without', out['eight tabs, all page processes, MB'], len(procs)), flush=True)
    finally: c.close()
    return out
try: res = {'with Nexus': measure(True), **({} if '--only' in sys.argv else {'without': measure(False)})}
finally: srv.stop()
res['version'] = json.load(open(pkg + '/manifest.json'))['version_name']; res['load'] = round(os.getloadavg()[0], 1)
if OUT: json.dump(res, open(OUT, 'w'), indent=1)
