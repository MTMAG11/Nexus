#!/usr/bin/env python3
"""Loads the PACKAGED extension into a real Chrome and drives it against a synthetic Schoology-like site.

Needs: macOS Google Chrome 136 or newer (or set CHROME), python3, openssl. It uses a temporary Chrome profile and a
temporary self-signed certificate, serves only synthetic pages from 127.0.0.1, and touches no real Schoology account.
Usage: tests/e2e/run.py <extracted-package-folder> <screenshot-folder>
"""
import sys, time, tempfile, json, base64, os, subprocess, ssl, threading, http.server
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP
PAGES = {
 '/home': '<div id="header" style="background:#2b5d9b;color:#fff;padding:12px"><b>school</b> <a class="profile" href="/user/{UID}/info" style="color:#fff">Alex Student</a> <a href="/messages" style="color:#fff">Messages</a></div><div id="body" style="padding:20px"><div id="native-feed"><h2>Recent Activity</h2><p>Teacher posted: Quote of the day</p></div></div>',
 '/course/101/materials': '<div id="header" style="background:#2b5d9b;color:#fff;padding:12px"><a class="profile" href="/user/{UID}/info" style="color:#fff">Alex Student</a></div><div id="body" style="padding:20px"><h2>AP Biology: Materials</h2><a href="/assignment/9001">Cell lab</a></div>',
 '/assignment/9001': '<div id="header" style="background:#2b5d9b;color:#fff;padding:12px"><a class="profile" href="/user/{UID}/info" style="color:#fff">Alex Student</a></div><div id="body" style="padding:20px"><h2>Cell lab</h2><form id="submit-form"><input type="file"><button>Submit</button></form></div>',
 '/course/101/quiz/5/take': '<div id="body"><h2>Quiz</h2></div>',
}
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        p = self.path.split('?')[0]
        body = PAGES.get(p)
        if body: body = body.replace('{UID}', '99999' if 'u=2' in self.path else '12345')
        self.send_response(200 if body else 404)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        self.end_headers()
        self.wfile.write(('<!doctype html><title>%s | Schoology</title><body style="margin:0;font:14px Arial">%s</body>' % (p, body or 'not found')).encode())
    def log_message(self, *a): pass

def start_server():
    d = tempfile.mkdtemp()
    subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', d + '/k.pem', '-out', d + '/c.pem', '-days', '2', '-subj', '/CN=test.schoology.com'], check=True, capture_output=True)
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', 8443), H)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(d + '/c.pem', d + '/k.pem')
    srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv

start_server()
EXT = sys.argv[1]; OUT = sys.argv[2]
BASE = 'https://test.schoology.com:8443'
results = []
def check(name, ok, detail=''):
    results.append((name, bool(ok), detail)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)
c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']
    check('the packaged extension loads with the expected id', ext == 'dnbacdgjknkfkiokddeebkfkaeeblbdd', ext)
    time.sleep(1.5)
    def targets(): return c.send('Target.getTargets')['targetInfos']
    sw = next((t for t in targets() if t['type'] == 'service_worker' and ext in t['url']), None)
    check('the background service worker is running', sw is not None)
    s_sw = c.attach(sw['targetId'])
    man = c.ev(s_sw, 'JSON.stringify(chrome.runtime.getManifest())')
    man = json.loads(man)
    check('manifest version 1.5.2 / 1.0.2', (man['version'], man['version_name']) == ('1.5.2', '1.0.2'), (man['version'], man['version_name']))
    perms = c.ev(s_sw, 'chrome.permissions.getAll().then(p=>JSON.stringify(p))')
    perms = json.loads(perms)
    check('granted permissions are only storage, offscreen, alarms and Schoology', sorted(perms['permissions']) == ['alarms', 'offscreen', 'storage'] and perms['origins'] == ['https://*.schoology.com/*'], perms)
    check('Native Messaging is not available until the Desk link is allowed', c.ev(s_sw, 'typeof chrome.runtime.sendNativeMessage') == 'undefined')
    now_ms = int(time.time() * 1000)
    seed = {'origin': BASE, 'courses': [{'id': '101', 'name': 'AP Biology', 'listed': True}, {'id': '102', 'name': 'English 10', 'listed': True}],
            'lastSync': {'at': now_ms - 600000, 'status': 'done', 'mode': 'quick'},
            'items': {'9001': {'schoologyId': '9001', 'title': 'Cell lab', 'courseId': '101', 'courseName': 'AP Biology', 'due': time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + 86400)), 'url': BASE + '/assignment/9001', 'seenAt': 1},
                      '9002': {'schoologyId': '9002', 'title': 'Essay draft', 'courseId': '102', 'courseName': 'English 10', 'due': time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + 3 * 86400)), 'url': BASE + '/assignment/9002', 'seenAt': 2}}}
    c.ev(s_sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(seed))
    def page(url):
        tid = c.send('Target.createTarget', {'url': url})['targetId']
        s = c.attach(tid); c.send('Page.enable', session=s); time.sleep(3)
        return tid, s
    def parts(s): return c.ev(s, "JSON.stringify([...document.querySelectorAll('[id^=nexus-ext]')].map(e=>e.id).sort())")
    def storage(key): return json.loads(c.ev(s_sw, "chrome.storage.local.get(%s).then(r=>JSON.stringify(r[%s]===undefined?null:r[%s]))" % (json.dumps(key), json.dumps(key), json.dumps(key))))
    # ---- first run: defaults, onboarding
    tid, s = page(BASE + '/home')
    p = json.loads(parts(s))
    check('first run on Schoology: Nexus button and welcome tour appear, nothing else', p == ['nexus-ext-launcher', 'nexus-ext-welcome'], p)
    check('first run default look is Enhanced', c.ev(s, "document.documentElement.getAttribute('data-nexus-mode')") == 'enhanced')
    c.shot(s, OUT + '/e2e-1-welcome.png')
    clickw = "(()=>{const r=document.getElementById('nexus-ext-welcome').shadowRoot;const b=[...r.querySelectorAll('button')].find(x=>x.textContent.trim()==='%s');if(!b)return false;b.click();return true})()"
    for step in range(8):
        done = False
        for label in ['Next', 'Finish', 'Done', 'Start using Nexus', 'Get started']:
            if c.ev(s, clickw % label): done = True; break
        time.sleep(0.8)
        if 'nexus-ext-welcome' not in parts(s): break
    st = storage('nx:settings')
    check('onboarding completes and is remembered', st and st.get('onboarded') is True and 'nexus-ext-welcome' not in parts(s), (st or {}).get('onboardingStep'))
    # ---- popup as a page: chips, theme dots, icon
    ptid, ps = page('chrome-extension://%s/src/popup.html' % ext)
    check('popup logo loads', c.ev(ps, "document.querySelector('img').naturalWidth") > 0)
    c.shot(ps, OUT + '/e2e-2-popup.png')
    clickp = "(()=>{const b=[...document.querySelectorAll('button')].find(x=>x.textContent.trim()==='%s');if(!b)return false;b.click();return true})()"
    check('popup: choosing Redesigned works', c.ev(ps, clickp % 'Redesigned')); time.sleep(2)
    check('mode saved as redesigned', storage('nx:settings')['mode'] == 'redesigned')
    time.sleep(1.5)
    p = json.loads(parts(s))
    check('page switches to the Redesigned workspace with the side rail and no launcher', p == ['nexus-ext-rail', 'nexus-ext-workspace'], p)
    cards = c.ev(s, "document.getElementById('nexus-ext-workspace').shadowRoot.querySelectorAll('article.ccard').length")
    check('dashboard shows both course cards', cards == 2, cards)
    check('no literal null/undefined in the workspace', not c.ev(s, "/\\b(null|undefined)\\b/.test(document.getElementById('nexus-ext-workspace').shadowRoot.textContent)"))
    check("Schoology's own header stays and the native feed is hidden reversibly", c.ev(s, "!document.getElementById('header').hasAttribute('data-nx-hidden') && document.getElementById('body').hasAttribute('data-nx-hidden')"))
    c.shot(s, OUT + '/e2e-3-redesigned-dashboard.png')
    # theme via popup dot
    check('popup: theme dot works', c.ev(ps, "(()=>{const b=document.querySelector('.themedot[aria-label=\"Theme Nexus Midnight\"]');if(!b)return false;b.click();return true})()")); time.sleep(2)
    check('theme applied to the page', c.ev(s, "document.documentElement.getAttribute('data-nexus-theme')") == 'midnight')
    c.shot(s, OUT + '/e2e-4-midnight.png')
    # course photo
    gif = base64.b64decode('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7'); gifpath = os.path.join(tempfile.mkdtemp(), 'tiny.gif')
    open(gifpath, 'wb').write(gif)
    doc = c.send('Runtime.evaluate', {'expression': "document.getElementById('nexus-ext-workspace').shadowRoot.querySelector('article.ccard input[type=file]')"}, s)
    oid = doc['result']['objectId']
    c.send('DOM.setFileInputFiles', {'files': [gifpath], 'objectId': oid}, s); time.sleep(2)
    allstore = json.loads(c.ev(s_sw, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
    check('choosing a GIF as a course picture saves it for that account', 'data:image/gif;base64,' in json.dumps({k: v for k, v in allstore.items() if k.startswith('nx:data')}), [k for k in allstore])
    bg = c.ev(s, "(()=>{const k=[...document.getElementById('nexus-ext-workspace').shadowRoot.querySelectorAll('article.ccard .cover')].map(e=>(e.getAttribute('style')||'').slice(0,160));return JSON.stringify(k)})()")
    check('the card now shows that picture', 'data:image/gif' in bg, bg)
    c.shot(s, OUT + '/e2e-4b-gif-cover.png')
    # rail navigation
    rail = lambda label: c.ev(s, "(()=>{const b=[...document.getElementById('nexus-ext-rail').shadowRoot.querySelectorAll('a,button')].find(x=>x.textContent.trim()==='%s');if(!b)return false;b.click();return true})()" % label)
    check('rail: Activity shows the native feed untouched', rail('Activity') and (time.sleep(1.5) or True) and c.ev(s, "document.getElementById('native-feed').offsetParent!==null && !document.getElementById('nexus-ext-workspace')"))
    c.shot(s, OUT + '/e2e-5-activity.png')
    check('rail: Assignments opens the assignment screen', rail('Dashboard') and (time.sleep(1) or True) and rail('Assignments') and (time.sleep(1.5) or True) and 'Cell lab' in c.ev(s, "document.getElementById('nexus-ext-workspace').shadowRoot.textContent"))
    c.shot(s, OUT + '/e2e-6-assignments.png')
    # original
    check('rail: Original restores Schoology exactly', rail('Original') and (time.sleep(1.5) or True) and json.loads(parts(s)) == ['nexus-ext-pill'] and c.ev(s, "document.querySelectorAll('[data-nx-hidden]').length") == 0 and c.ev(s, "!document.documentElement.hasAttribute('data-nexus-mode')"))
    # popup truth after original: popup is a normal tab here, so ask page controller directly
    tabstate = lambda act=None: json.loads(c.ev(s_sw, "chrome.tabs.query({url:'%s/home*'}).then(t=>chrome.tabs.sendMessage(t[0].id,%s)).then(r=>JSON.stringify(r))" % (BASE, json.dumps({'type': 'nxTabAction', 'action': act} if act else {'type': 'nxTabState'}))))
    check('the popup asks the tab and is told the original is showing', tabstate()['original'] is True)
    c.send('Target.activateTarget', {'targetId': tid})
    check('the popup can bring Nexus back on that tab', tabstate('restore')['original'] is False and (time.sleep(2) or True) and 'nexus-ext-workspace' in parts(s))
    tabstate('original'); time.sleep(1.5)
    check('Turn on pill brings Nexus back', c.ev(s, "(()=>{const b=document.getElementById('nexus-ext-pill').shadowRoot.querySelector('button');b.click();return true})()") and (time.sleep(2) or True) and 'nexus-ext-workspace' in parts(s))
    # classic via popup
    c.ev(ps, clickp % 'Classic'); time.sleep(2.5)
    p = json.loads(parts(s)); check('Classic: only the Nexus button', p == ['nexus-ext-launcher'], p)
    check('Classic leaves the page untouched', c.ev(s, "!document.documentElement.hasAttribute('data-nexus-mode') && document.querySelectorAll('[data-nx-hidden]').length===0"))
    c.ev(ps, clickp % 'Enhanced'); time.sleep(2.5)
    p = json.loads(parts(s)); check('Enhanced: Nexus button, themed page', p == ['nexus-ext-launcher'] and c.ev(s, "document.documentElement.getAttribute('data-nexus-mode')") == 'enhanced', p)
    c.shot(s, OUT + '/e2e-7-enhanced.png')
    # protected + assignment pages in Redesigned
    c.ev(ps, clickp % 'Redesigned'); time.sleep(1.5)
    atid, a = page(BASE + '/assignment/9001')
    check('assignment page: summary shown and the native submission form is untouched and visible', 'nexus-ext-chrome' in parts(a) and c.ev(a, "(()=>{const f=document.getElementById('submit-form');return f.offsetParent!==null && !f.closest('[data-nx-hidden]')})()"), parts(a))
    qtid, q = page(BASE + '/course/101/quiz/5/take')
    check('quiz/test page: Nexus adds nothing', json.loads(parts(q)) == [] and not c.ev(q, "document.documentElement.hasAttribute('data-nexus-mode')"))
    # app page
    app_tid, ap = page('chrome-extension://%s/src/app/app.html' % ext)
    check('extension page (Open Nexus) renders the dashboard', 'AP Biology' in c.ev(ap, "document.body.innerText") or 'Dashboard' in c.ev(ap, "document.body.innerText"))
    c.shot(ap, OUT + '/e2e-8-app.png')
    # refresh from popup
    c.ev(ps, clickp % 'Refresh'); time.sleep(8)
    ls = storage('lastSync'); sync = storage('sync')
    check('Refresh against a page with no courses ends cleanly (no hang, no crash)', not (sync and sync.get('running')), (ls, sync))
    # persistence across reload
    c.send('Page.reload', session=s); time.sleep(3)
    check('settings persist across a page reload (Redesigned dashboard returns)', 'nexus-ext-workspace' in parts(s))
    # Desk pages work with the link off
    dtid, d = page('chrome-extension://%s/src/desk.html' % ext)
    dtext = c.ev(d, "document.body.innerText")
    check('the Nexus Desk sync page opens without errors when the link is off', len(dtext) > 20 and 'undefined' not in dtext and 'TypeError' not in dtext, dtext[:200])
    c.shot(d, OUT + '/e2e-9-desk-off.png')
    # account switch: a different signed-in account must not see the first account's courses or assignments
    btid, b = page(BASE + '/home?u=2')
    wtext = c.ev(b, "(document.getElementById('nexus-ext-workspace')||{shadowRoot:{textContent:''}}).shadowRoot.textContent")
    check('a different Schoology account sees none of the first account\'s courses or assignments', 'AP Biology' not in wtext and 'Cell lab' not in wtext and 'Essay draft' not in wtext, wtext[:200])
    check('and gets a clean, honest empty dashboard (the earlier list was cleared on the switch)', 'Nothing collected yet' in wtext or 'different Schoology account' in wtext or 'cannot tell' in wtext, wtext[:200])
    c.shot(b, OUT + '/e2e-10-other-account.png')
    # no native messaging was ever requested
    check('the Desk link stays off by default', storage('nx:settings')['features']['desk'] is False)
finally:
    c.close()
fails = [r for r in results if not r[1]]
print('RESULT: %d checks, %d failures' % (len(results), len(fails)))
