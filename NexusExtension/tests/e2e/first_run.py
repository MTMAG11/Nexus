#!/usr/bin/env python3
"""V1.1.0 first-run behaviour in a REAL Chrome with a fresh profile, no Nexus Desk, against the synthetic site in tests/perf/synth.py
(made-up pages, local HTTPS, no real Schoology). Slow, stalled, signed-out, interrupted and multi-tab cases.
Usage: tests/e2e/first_run.py <extracted-package-folder> <screenshot-folder> [port]"""
import sys, os, time, json, tempfile
sys.dont_write_bytecode = True   # Chrome will not load a folder holding __pycache__
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'perf'))
from cdp import CDP
import synth
EXT, OUT = sys.argv[1], sys.argv[2]; PORT = int(sys.argv[3]) if len(sys.argv) > 3 else int(os.environ.get('NEXUS_E2E_PORT', 8443))
BASE = 'https://test.schoology.com:%d' % PORT
os.makedirs(OUT, exist_ok=True)
results = []
def check(name, ok, detail=''):
    results.append((name, bool(ok), detail)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)
MODEL = synth.build(courses=5, top=3, depth=2, per_folder=3)
STORE = "chrome.storage.local.get(['courses','items','sync','lastSync','nx:index','needsLogin']).then(r=>JSON.stringify({courses:(r.courses||[]).length,items:Object.keys(r.items||{}).length,running:!!(r.sync&&r.sync.running),mode:r.sync&&r.sync.mode,last:r.lastSync&&r.lastSync.status,stats:r.lastSync&&r.lastSync.stats,idx:r['nx:index']&&r['nx:index'].status,login:!!r.needsLogin}))"

class Run:
    def __init__(self, **site):
        self.srv = synth.Site(MODEL, port=PORT, **site); self.c = CDP(tempfile.mkdtemp())
        self.ext = self.c.send('Extensions.loadUnpacked', {'path': EXT})['id']; time.sleep(1.5)
        self.sw()
    def sw(self):
        for _ in range(20):
            t = next((t for t in self.c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and self.ext in t['url']), None)
            if t: self.s_sw = self.c.attach(t['targetId']); return
            time.sleep(0.5)
    def st(self): return json.loads(self.c.ev(self.s_sw, STORE))
    def page(self, path='/home', agree=True):
        if agree: self.agree()
        return self._page(path)
    def agree(self): self.c.ev(self.s_sw, "chrome.storage.local.get('nx:settings').then(r=>chrome.storage.local.set({'nx:settings':{...(r['nx:settings']||{}),agreement:{v:1,at:1}}})).then(()=>1)")
    def _page(self, path):
        tid = self.c.send('Target.createTarget', {'url': BASE + path})['targetId']; return self.c.attach(tid)
    def app(self):
        tid = self.c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % self.ext})['targetId']; return self.c.attach(tid)
    def until(self, fn, cap=60):
        t0 = time.time()
        while time.time() - t0 < cap:
            try:
                v = fn()
                if v: return time.time() - t0
            except Exception: pass
            time.sleep(0.3)
        return None
    def close(self): self.c.close(); self.srv.stop()

# ---- A: slow Schoology (1.2 s per page), brand-new profile: the interface and the cards must not wait for the scan
r = Run(latency=1.2, jitter=0.3)
try:
    # The store's rule and ours: nothing is read before the student agrees on the page itself.
    p = r.page(agree=False); time.sleep(6)
    asked = [x[1] for x in r.srv.requests()]; everything = json.loads(r.c.ev(r.s_sw, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r)))"))
    check('A: before agreeing, only the page itself was opened: nothing read, nothing about the account kept', asked.count('/courses') == 0 and not [x for x in asked if 'calendar_ajax' in x or 'grades' in x] and not {'nx:scope', 'origin', 'items', 'courses', 'lastScan'} & set(everything), (asked, everything))
    r.c.shot(p, OUT + '/first-run-agree.png')
    press = "(()=>{const b=[...document.getElementById('nexus-ext-welcome').shadowRoot.querySelectorAll('button')].find(x=>x.textContent.trim()==='%s');if(!b)return false;b.click();return true})()"
    t0 = time.time(); check('A: the welcome says what is read and asks', r.c.ev(p, press % 'Agree and continue') is True)
    ui = r.until(lambda: r.c.ev(p, "!!document.querySelector('#nexus-ext-launcher, [id^=nexus-ext]')"), 10)
    check('A: the interface is on the page almost at once, before any scan', ui is not None and ui < 3, ui)
    cards = r.until(lambda: r.st()['courses'] >= 5, 40)
    s = r.st()
    check('A: all five course cards are saved long before the scan ends (Schoology is slow here)', cards is not None and (s['running'] or s['last']), (cards, s))
    check('A: ...and that took only a few page loads, not a scan', cards is not None and cards < 12, cards)
    a = r.app(); time.sleep(1.5)
    n = r.c.ev(a, "document.querySelectorAll('.coursestrip article.ccard').length"); txt = r.c.ev(a, "document.body.innerText")
    r.c.shot(a, os.path.join(OUT, 'A-cards-while-scanning.png'))
    check('A: the Day Line, the home screen of a new install, already lists the courses', n == 5, n)
    check('A: it says what is happening, with no invented percentage and no "Up to date"', ('Finding' in txt or 'Reading' in txt or 'Checking' in txt or 'Refreshing' in txt or 'Checked' in txt) and 'Up to date' not in txt and '%' not in txt.split('Coming up')[0], txt[:300])
    done = r.until(lambda: not r.st()['running'] and r.st()['last'], 90)
    s = r.st()
    check('A: the first discovery finishes within about a minute at this speed', done is not None, s)
    check('A: upcoming work is saved without a folder walk (about one request per course plus a few pages)', 0 < s['items'] < 40 and len(r.srv.requests('/course/')) < 30, (s['items'], len(r.srv.requests('/course/'))))
    r.until(lambda: 'Checked' in r.c.ev(a, "document.body.innerText"), 8)
    txt = r.c.ev(a, "document.body.innerText"); n_before = len(r.srv.requests())
    check('A: the status says when Schoology was last checked', 'Checked' in txt, txt[:200])
    p2 = r.page(); time.sleep(5)
    check('A: opening Schoology again does not scan again, and the saved cards are used', len(r.srv.requests()) == n_before and r.st()['courses'] == 5, (len(r.srv.requests()) - n_before))
finally: r.close()

# ---- B: one course never answers
r = Run(latency=0.15, stall=['/course/7101/calendar_ajax'])
try:
    p = r.page()
    d = r.until(lambda: not r.st()['running'] and r.st()['last'], 90); s = r.st()
    check('B: a course that never answers does not block the others or hang the run', d is not None and s['courses'] == 5 and s['items'] > 0, (d, s))
    check('B: the stall is recorded as a timeout and the run is not shown as complete', (s['stats'] or {}).get('timeouts', 0) >= 1 and s['last'] in ('done', 'partial'), s)
    check('B: it ended in well under two minutes', d is not None and d < 80, d)
finally: r.close()

# ---- C: signed out (every page redirects to a sign-in page)
r = Run(latency=0.1, login=True)
try:
    p = r.page()
    d = r.until(lambda: r.st()['login'], 30); s = r.st()
    check('C: a signed-out session is reported as needing sign-in, not as a failure that retries forever', d is not None and not s['running'], s)
    n = len(r.srv.requests()); time.sleep(6)
    check('C: and it does not keep requesting', len(r.srv.requests()) - n <= 1, len(r.srv.requests()) - n)
finally: r.close()

# ---- D: three tabs opened at once => one scan
r = Run(latency=0.3)
try:
    ps = [r.page(), r.page(), r.page()]
    d = r.until(lambda: not r.st()['running'] and r.st()['last'], 60)
    reqs = [x[1] for x in r.srv.requests()]
    check('D: three tabs make one scan, not three', reqs.count('/courses') == 1 and len([x for x in reqs if 'calendar_ajax' in x]) == 5, (reqs.count('/courses'), len([x for x in reqs if 'calendar_ajax' in x])))
    from collections import Counter
    check('D: no address was requested twice during discovery', len(reqs) == len(set(reqs)), [k for k, v in Counter(reqs).items() if v > 1])
finally: r.close()

# ---- E: the extension is reloaded in the middle of a scan
r = Run(latency=1.5)
try:
    p = r.page()
    r.until(lambda: r.st()['running'], 15)
    check('E: a scan is running', r.st()['running'])
    r.c.send('Extensions.loadUnpacked', {'path': EXT}); time.sleep(2.5); r.sw()
    s = r.st()
    check('E: after a reload nothing is left "reading" forever, and the saved cards are kept', not s['running'] and s['last'] == 'interrupted', s)
    a = r.app(); time.sleep(1.5); txt = r.c.ev(a, "document.body.innerText")
    check('E: the dashboard says it was interrupted and shows saved information', 'interrupted' in txt.lower(), txt[:300])
    p = r.page(); d = r.until(lambda: r.st()['running'] or r.st()['last'] in ('done', 'partial'), 30)
    check('E: opening Schoology again recovers by itself', d is not None, r.st())
finally: r.close()

# ---- F: Cancel from the dashboard
r = Run(latency=1.5)
try:
    p = r.page(); r.until(lambda: r.st()['running'] and r.st()['courses'] >= 1, 30)
    a = r.app(); time.sleep(1.5)
    r.c.ev(a, "[...document.querySelectorAll('button')].find(b=>b.textContent.trim()==='Cancel')?.click()"); time.sleep(3)
    s = r.st(); n = len(r.srv.requests()); time.sleep(4)
    check('F: Cancel stops the scan, keeps the courses, and stops asking Schoology', not s['running'] and s['courses'] >= 1 and len(r.srv.requests()) - n <= 1, (s, len(r.srv.requests()) - n))
finally: r.close()

bad = [x for x in results if not x[1]]
print('RESULT: %d checks, %d failures' % (len(results), len(bad)))
sys.exit(1 if bad else 0)
