#!/usr/bin/env python3
"""The Beta Program from the dashboard to the website, in a real Chrome: python3 -I -B Website/check-beta.py [folder for pictures]
The service and the dashboard run on this computer with an empty database, and every word and address is invented. Needs `npm ci` in Cloud/. Builds Website/site for that service: build it again before deploying."""
import base64, http.server, json, os, shutil, subprocess, sys, tempfile, threading, time
sys.dont_write_bytecode = True; W = os.path.dirname(os.path.abspath(__file__)); R = os.path.dirname(W); sys.path.insert(0, R + '/NexusExtension/tests/e2e')
from cdp import CDP
OUT = sys.argv[1] if len(sys.argv) > 1 else ''; API = 'http://localhost:8787'; ADMIN = 'http://localhost:8788'; SITE = 'http://localhost:8091/'; results = []
LINK = 'https://drive.google.com/file/d/' + 'INVENTED_' * 4 + '/view'
def check(name, got, want=True): ok = got == want; results.append(ok); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
subprocess.run([sys.executable, '-I', '-B', W + '/build.py', '--feedback=' + API, '--turnstile='], check=True, stdout=subprocess.DEVNULL)
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=W + '/site')
    def log_message(self, *a): pass
site = http.server.ThreadingHTTPServer(('127.0.0.1', 8091), H); threading.Thread(target=site.serve_forever, daemon=True).start()
tmp = tempfile.mkdtemp(); srv = subprocess.Popen(['node', 'test/serve.mjs', '--launch'], cwd=R + '/Cloud', stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True); c = None
def ask(word): srv.stdin.write(word + '\n'); srv.stdin.flush(); return srv.stdout.readline().strip()
class Tab:
    def __init__(self, url, w=1280, h=900):
        self.s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=self.s); c.send('Emulation.setFocusEmulationEnabled', {'enabled': True}, self.s); self.size(w, h); self.go(url)
    def go(self, url): c.send('Page.navigate', {'url': url}, session=self.s); time.sleep(.6)
    def size(self, w, h): c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': h, 'deviceScaleFactor': 1, 'mobile': w < 500}, self.s)
    def js(self, x): return c.ev(self.s, x)
    def until(self, x, limit=10):
        end = time.time() + limit
        while time.time() < end:
            try:
                if self.js('!!(%s)' % x): return True
            except RuntimeError: pass
            time.sleep(.1)
        return False
    def has(self, t, limit=10): return self.until('document.body.innerText.includes(%s)' % json.dumps(t), limit)
    def press(self, t, where='main'): self.until("[...document.querySelectorAll('%s button')].some((x)=>x.textContent.trim()===%s&&!x.disabled)" % (where, json.dumps(t)), 5); return self.js("(()=>{const b=[...document.querySelectorAll('%s button')].find((x)=>x.textContent.trim()===%s);if(!b)return false;b.click();return true})()" % (where, json.dumps(t)))
    def fill(self, label, v): return self.js("(()=>{const l=[...document.querySelectorAll('main label')].find((x)=>x.textContent.startsWith(%s)),i=l&&l.querySelector('input,textarea');if(!i)return false;i.value=%s;i.dispatchEvent(new Event('input',{bubbles:true}));return true})()" % (json.dumps(label), json.dumps(v)))
    def shot(self, name, whole=False):
        if OUT: os.makedirs(OUT, exist_ok=True); time.sleep(.9); open(OUT + '/' + name + '.png', 'wb').write(base64.b64decode(c.send('Page.captureScreenshot', {'format': 'png', 'captureBeyondViewport': whole}, session=self.s)['data']))
try:
    check('the service is up', srv.stdout.readline().strip(), 'ready'); c = CDP(tmp)
    w = Tab(SITE + 'beta.html'); check('with nothing published the page says so, and offers no download', [w.has('There’s no beta right now'), w.js("document.querySelector('[data-release]').hidden"), w.js("document.querySelector('[data-get]').hasAttribute('href')")], [True, True, False]); w.shot('none')
    a = Tab('about:blank', 1280, 950); c.send('WebAuthn.enable', session=a.s); c.send('WebAuthn.addVirtualAuthenticator', {'options': {'protocol': 'ctap2', 'transport': 'internal', 'hasResidentKey': True, 'hasUserVerification': True, 'isUserVerified': True, 'automaticPresenceSimulation': True}}, session=a.s)
    a.go(ADMIN + '/#betas'); a.until("document.querySelector('input[type=password]')"); check('without the passkey the dashboard shows nothing of it', a.js("/Beta releases/.test(document.body.innerText)"), False)
    a.js("(()=>{document.querySelector('input[type=password]').value='only-for-this-test-of-it'})()"); a.press('Add a passkey', 'body'); check('signed in, the section is there and empty', a.has('No betas yet.')); a.shot('dash-empty')
    a.press('New beta'); a.until("/New beta/.test(document.querySelector('main h1').innerText)"); check('the release date is today', a.js("document.querySelector('input[type=date]').value"), time.strftime('%Y-%m-%d'))
    check('the version is filled in', a.js("[...document.querySelectorAll('main label')].find((x)=>x.textContent.startsWith('Version')).querySelector('input').value"), '1.5.0'); a.fill('Version', ''); a.press('Publish'); check('an empty one is asked for', a.has('Fill in the version first')); a.fill('Version', '1.5.0'); a.fill('Build', '2026-12-31 abcdef1'); a.fill('What changed', 'A first thing\n<b>A second thing</b>'); a.fill('Google Drive link', 'https://example.com/nexus.zip'); a.press('Save draft'); check('another address than Google Drive is refused, and what was typed stays', [a.has('not a link to a file in Google Drive'), a.js("document.querySelector('main textarea').value.length")], [True, 35])
    a.fill('Google Drive link', ''); a.press('Save draft'); check('a draft is saved without a link', a.until("/^#betas\\/[a-f0-9]{16}$/.test(location.hash)&&/Draft/.test(document.querySelector('main').innerText)"))
    a.press('Publish'); a.press('Publish', 'dialog'); check('without a link it is not published', a.has('Put in the Google Drive link first.')); w.go(SITE + 'beta.html'); check('and the website knows nothing of the draft', [w.has('There’s no beta right now'), w.js("document.body.innerText.includes('A first thing')")], [True, False])
    a.fill('Google Drive link', LINK); a.fill('Known issues', 'One known problem'); a.shot('dash-draft'); a.press('Publish'); a.has('Everyone can see it'); a.press('Publish', 'dialog'); check('published', a.has('On the website now')); a.shot('dash-live')
    time.sleep(.5); w.go('about:blank'); c.send('Network.enable', session=w.s); c.send('Network.setCacheDisabled', {'cacheDisabled': True}, w.s); w.go(SITE + 'beta.html'); check('the website shows it without being built again', w.until("!document.querySelector('[data-release]').hidden"))
    check('its version, notes, problems and download', json.loads(w.js("JSON.stringify([document.querySelector('[data-version]').textContent,/build 2026-12-31 abcdef1/.test(document.querySelector('[data-day]').textContent),[...document.querySelectorAll('[data-notes] li')].map((x)=>x.textContent),[...document.querySelectorAll('[data-issues] li')].map((x)=>x.textContent),document.querySelector('[data-get]').href])")), ['Nexus 1.5.0 beta', True, ['A first thing', '<b>A second thing</b>'], ['One known problem'], LINK]); w.shot('live'); w.shot('live-whole', True)
    w.size(390, 844); check('it fits a phone', w.js('document.documentElement.scrollWidth<=innerWidth')); w.js("document.querySelector('.newest').scrollIntoView()"); w.shot('phone'); w.size(1280, 900)
    a.fill('Known issues', ''); a.press('Save the changes'); a.press('Change it', 'dialog'); time.sleep(1); w.go(SITE + 'beta.html?2'); check('a change is there too', w.has('None that I know of.'))
    a.press('Withdraw'); check('withdrawing says what happens', a.until("/no beta right now/.test(document.querySelector('dialog').innerText)")); a.press('Withdraw', 'dialog'); check('withdrawn', a.has('Publish again')); time.sleep(.5); w.go(SITE + 'beta.html?3'); check('and gone from the website', [w.has('There’s no beta right now'), w.js("document.querySelector('[data-get]').hasAttribute('href')")], [True, False])
    a.js("location.hash='betas/new';0"); a.until("/New beta/.test(document.querySelector('main h1').innerText)"); a.fill('Build', '2027-01-01 abcdef2'); a.fill('What changed', 'A newer thing'); a.fill('Google Drive link', LINK); a.press('Publish'); a.has('Everyone can see it'); a.press('Publish', 'dialog')
    check('the same version again: a second question says so', a.has('the same version as an earlier beta (1.5.0, build 2026-12-31 abcdef1)')); a.shot('dash-same'); a.press('Publish anyway', 'dialog'); check('and it is published', a.has('On the website now')); time.sleep(.5); w.go(SITE + 'beta.html?4'); check('the website has the new one', w.has('abcdef2'))
    # A beta of the extension as testers have it says what it is, in the one header no page can write.
    pkg = tmp + '/ext'; shutil.copytree(R + '/NexusExtension', pkg, ignore=shutil.ignore_patterns('tests', 'build', 'docs', 'store', 'own', 'scripts')); m = open(pkg + '/manifest.json', encoding='utf8').read(); open(pkg + '/manifest.json', 'w', encoding='utf8').write(m.replace('https://nexus-api.nexusdesk-dev.workers.dev', API)); sw = c.worker(c.send('Extensions.loadUnpacked', {'path': pkg})['id'])
    c.ev(sw, "fetch('%s/v1/feedback',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({kind:'bug',product:'extension',version:'1.5.0',text:'An invented problem'})}).then((r)=>r.status)" % API)
    a.js("location.hash='inbox?status=all&channel=beta';0"); check('feedback from the beta is marked and can be picked out', [a.has('An invented problem'), a.has('Extension 1.5.0, beta', 3)], [True, True]); a.shot('dash-inbox'); a.js("location.hash='inbox?status=all&channel=stable';0"); check('and is not among the store’s', a.has('Nothing here.'))
    a.js("location.hash='versions';0"); check('the versions count them apart', a.has('From a beta')); a.shot('dash-versions'); a.js("location.hash='record';0"); check('the record has what was done', [a.has(x, 5) for x in ('wrote a beta', 'published a beta', 'withdrew a beta')], [True] * 3)
finally:
    if c: c.close()
    try: ask('end')
    except OSError: pass
    srv.terminate(); site.shutdown(); shutil.rmtree(tmp, ignore_errors=True)
print('RESULT: %d checks, %d failures' % (len(results), results.count(False))); sys.exit(1 if False in results else 0)
