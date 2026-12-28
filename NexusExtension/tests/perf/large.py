#!/usr/bin/env python3
"""A very large account in a real Chrome: python3 -I tests/perf/large.py <package folder or zip> [assignments, 4000]
Time until each screen is drawn, and how much of the page's memory it takes. Invented data."""
import json, os, shutil, statistics, sys, tempfile, time, zipfile
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, '..', 'e2e')]
import synth
from cdp import CDP
SRC = os.path.abspath(sys.argv[1]); N = int(sys.argv[2]) if len(sys.argv) > 2 else 4000; PORT = int(os.environ.get('NEXUS_E2E_PORT', '8473')); BASE = 'https://test.schoology.com:%d' % PORT; pkg = os.path.join(tempfile.mkdtemp(), 'x')
if SRC.endswith('.zip'): zipfile.ZipFile(SRC).extractall(pkg); pkg = pkg if os.path.exists(pkg + '/manifest.json') else next(os.path.join(pkg, d) for d in os.listdir(pkg) if os.path.exists(os.path.join(pkg, d, 'manifest.json')))
else: shutil.copytree(SRC, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
srv = synth.Site(synth.build(courses=1, top=1, depth=1, per_folder=1), latency=0, jitter=0, port=PORT); c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; sw = c.worker(ext); now = int(time.time() * 1000); d = lambda i: time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + (i % 300 - 240) * 86400))
    items = {str(80000 + i): {'schoologyId': str(80000 + i), 'title': 'Invented task %d about a thing' % i, 'courseId': str(7100 + i % 12), 'courseName': 'Course %d' % (i % 12), 'due': d(i), 'description': 'Read the pages and answer. ' * 25, 'url': BASE + '/assignment/%d' % (80000 + i), 'kind': 'assignment', 'seenAt': now, 'fetchedAt': now} for i in range(N)}
    seed = {'items': items, 'courses': [{'id': str(7100 + i), 'name': 'Course %d' % i, 'section': 'S'} for i in range(12)], 'origin': BASE, 'nx:scope': 'test.schoology.com:%d|12345' % PORT, 'lastSync': {'at': now, 'status': 'done', 'mode': 'quick', 'new': 0, 'changed': 0, 'unchanged': 0}, 'autoAt': now, 'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': 'nexus-light'}}
    c.ev(sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(seed)); print('stored', c.ev(sw, 'chrome.storage.local.getBytesInUse(null)') // 1024, 'KB for', N)
    s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s); c.send('Performance.enable', session=s)
    W = "document.getElementById('nexus-ext-workspace')?.shadowRoot"; t = []
    for _ in range(5):
        c.send('Page.navigate', {'url': BASE + '/home'}, session=s); end = time.time() + 30
        while time.time() < end:
            try:
                v = c.ev(s, "%s?.querySelector('main h1')?performance.now():0" % W)
                if v: t.append(v); break
            except RuntimeError: pass
            time.sleep(.01)
    print('home drawn after opening, ms          %6.0f' % statistics.median(t))
    for v in ('assignments', 'courses', 'calendar', 'grades', 'search', 'library', 'settings', 'home'):
        r = json.loads(c.ev(s, "(async()=>{const t=performance.now();location.hash='#nexus/%s';await new Promise((r)=>window.addEventListener('hashchange',()=>setTimeout(r),{once:true}));await new Promise((r)=>requestAnimationFrame(()=>setTimeout(r)));const n=%s.querySelectorAll('*').length;return JSON.stringify([performance.now()-t,n])})()" % (v, W))); print('%-37s %6.0f   %d elements' % (v + ', ms', *r)); time.sleep(.3)
    r = c.ev(s, "(async()=>{location.hash='#nexus/search';await new Promise((r)=>setTimeout(r,300));const o=[];for(const q of ['t','ta','thing','task 39','zz']){const i=%s.querySelector('main input[type=search]'),t=performance.now();i.value=q;i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new Event('change',{bubbles:true}));await new Promise((r)=>requestAnimationFrame(()=>setTimeout(r)));o.push(Math.round(performance.now()-t));await new Promise((r)=>setTimeout(r,400))}return o.join()})()" % W); print('search, typed to next frame, ms       ', r)
    c.send('HeapProfiler.collectGarbage', session=s); print('script memory, MB                      %.1f' % ({m['name']: m['value'] for m in c.send('Performance.getMetrics', session=s)['metrics']}['JSHeapUsedSize'] / 1048576))
finally: c.close(); srv.stop()
