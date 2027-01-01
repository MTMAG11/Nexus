#!/usr/bin/env python3
"""Opens the built website in a real Chrome (headless): python3 -I -B Website/build.py && python3 -I -B Website/check.py [folder for pictures]
Every page fits a phone and a computer and loads nothing from elsewhere; the demo is the real Nexus and answers. About 30 seconds; nothing leaves this Mac."""
import base64, http.server, json, os, sys, tempfile, threading, time
sys.dont_write_bytecode = True; W = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.dirname(W) + '/NexusExtension/tests/e2e')
from cdp import CDP
OUT = sys.argv[1] if len(sys.argv) > 1 else None; missing = []
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=W + '/site')
    def log_message(self, *a): pass
    def send_error(self, code, *a): missing.append('%s %s' % (code, self.path)); super().send_error(code, *a)
    def copyfile(self, a, b):
        try: super().copyfile(a, b)
        except OSError: pass
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start(); BASE = 'http://127.0.0.1:%d/' % srv.server_port
c = CDP(tempfile.mkdtemp(), ('--host-resolver-rules=MAP *.cloudflareinsights.com ~NOTFOUND, MAP cloudflareinsights.com ~NOTFOUND, MAP *.workers.dev ~NOTFOUND',)); results = []
def check(name, got, want=True): ok = got == want; results.append(ok); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %s, want %s' % (str(got)[:500], want)), flush=True)
def open_(url, w=1280, h=800):
    s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s); c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': h, 'deviceScaleFactor': 1, 'mobile': w < 500}, session=s); c.send('Page.navigate', {'url': BASE + url}, session=s); time.sleep(1.2); return s
def picture(s, name):
    if OUT: os.makedirs(OUT, exist_ok=True); open(OUT + '/' + name + '.png', 'wb').write(base64.b64decode(c.send('Page.captureScreenshot', {'format': 'png'}, session=s)['data']))
def until(f, cap=15):
    end = time.time() + cap
    while time.time() < end:
        try:
            if f(): return True
        except RuntimeError: pass
        time.sleep(.2)
    return False
try:
    for f in sorted(x for x in os.listdir(W + '/site') if x.endswith('.html') and not x.startswith('google')):      # Google's own file is no page
        for w in (390, 1280):
            s = open_(f, w); r = json.loads(c.ev(s, "JSON.stringify([document.documentElement.scrollWidth<=innerWidth,!!document.querySelector('h1'),performance.getEntriesByType('resource').filter((e)=>!e.name.startsWith(location.origin)&&!e.name.startsWith('data:')&&!e.name.startsWith('blob:')%s).map((e)=>e.name),/not affiliated with/.test(document.querySelector('footer').innerText)])".replace('%s', "&&!e.name.startsWith('https://challenges.cloudflare.com/')" if f == 'feedback.html' else "&&!/^https:\\/\\/nexus-api\\.[a-z0-9-]+\\.workers\\.dev\\/v1\\/beta$/.test(e.name)" if f == 'beta.html' else "&&!/^https:\\/\\/(static\\.)?cloudflareinsights\\.com\\//.test(e.name)" ), raw=True)); check('%s at %d: fits, has its title, asks nobody else, says it is independent' % (f, w), r, [True, True, [], True]); picture(s, '%s-%d' % (f[:-5], w))
            c.send('Page.navigate', {'url': 'about:blank'}, session=s)
    s = open_('demo/index.html'); text = lambda: c.ev(s, 'document.body.innerText', raw=True) or ''; go = lambda v: c.ev(s, "location.hash='#%s';0" % v, raw=True)
    check('the demo draws the home page with its courses', until(lambda: 'Algebra' in text() and 'Customize' in text())); picture(s, 'demo-home')
    check('its background runs', c.ev(s, "document.body.dataset.broken||''", raw=True), '')
    go('grades'); check('the grades are there', until(lambda: 'Overview' in text() and '%' in text())); go('calendar'); check('and the calendar', until(lambda: 'New event' in text())); picture(s, 'demo-calendar')
    go('settings'); check('Settings shows what the store has: no Nexus Desk, no test service', [until(lambda: 'School schedule' in text()), 'Nexus Desk' in text(), 'Test service' in text()], [True, False, False])
    check('a change is kept', c.ev(s, "chrome.runtime.sendMessage({type:'nxSettings',patch:{voice:'plain'}}).then((r)=>r.ok&&r.settings.voice)", raw=True), 'plain')
    check('no file is missing', [x for x in missing if 'favicon' not in x], [])
finally: c.close(); srv.shutdown()
print('RESULT: %d checks, %d failures' % (len(results), results.count(False))); sys.exit(1 if False in results else 0)
