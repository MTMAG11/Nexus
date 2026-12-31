#!/usr/bin/env python3
"""Loads the PACKAGED extension into a real Chrome and drives it against a synthetic Schoology-like site.

Needs: macOS Google Chrome 136 or newer (or set CHROME), python3, openssl. It uses a temporary Chrome profile and a
temporary self-signed certificate, serves only synthetic pages from 127.0.0.1, and touches no real Schoology account.
Usage: tests/e2e/run.py <extracted-package-folder> <screenshot-folder>
"""
import sys, time, tempfile, json, base64, os, subprocess, ssl, threading, http.server, struct
VER = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'version.json')))
sys.dont_write_bytecode = True   # Chrome will not load a folder holding __pycache__
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP
PORT = int(os.environ.get('NEXUS_E2E_PORT', 8443))   # give each script its own to run several at once
PAGES = {
 '/home': '<div id="header" style="background:#2b5d9b;color:#fff;padding:12px"><b>school</b> <a class="profile" href="/user/{UID}/info" style="color:#fff">Alex Student</a> <a href="/messages" style="color:#fff">Messages</a></div><div id="body" style="padding:20px"><div id="native-feed"><h2>Recent Activity</h2><p>Teacher posted: Quote of the day</p></div></div>',
 '/course/101/materials': '<div id="header" style="background:#2b5d9b;color:#fff;padding:12px"><a class="profile" href="/user/{UID}/info" style="color:#fff">Alex Student</a></div><div id="body" style="padding:20px"><h2>AP Biology: Materials</h2><a href="/assignment/9001">Cell lab</a></div>',
 '/assignment/9001': '<div id="header" style="background:#2b5d9b;color:#fff;padding:12px"><a class="profile" href="/user/{UID}/info" style="color:#fff">Alex Student</a></div><div id="body" style="padding:20px"><h2>Cell lab</h2><form id="submit-form"><input type="file"><button>Submit</button></form></div>',
 '/course/101/quiz/5/take': '<div id="body"><h2>Quiz</h2></div>',
}
def anim_gif():
    # two 1x1 frames, red then blue, 7/100 s and 11/100 s, looping forever: if it is really animating, successive screenshots differ
    frame = lambda k, data: b'\x21\xf9\x04\x00' + struct.pack('<H', 7 + 4 * k) + b'\x00\x00' + b'\x2c' + struct.pack('<HHHHB', 0, 0, 1, 1, 0) + b'\x02\x02' + data + b'\x00'
    return (b'GIF89a' + struct.pack('<HHBBB', 1, 1, 0x80, 0, 0) + bytes([255, 0, 0, 0, 0, 255]) + b'\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00'
            + frame(0, b'\x44\x01') + frame(1, b'\x4c\x01') + b'\x3b')
ANIM = anim_gif()
SEEN = []      # (host, path, referer) for every picture request, so the tests can prove what the browser sent
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        p = self.path.split('?')[0]
        if p.endswith('.gif') and p != '/missing.gif':
            SEEN.append((self.headers.get('Host', ''), p, self.headers.get('Referer')))
            self.send_response(200); self.send_header('Content-Type', 'image/gif'); self.send_header('Content-Length', str(len(ANIM))); self.end_headers(); self.wfile.write(ANIM); return
        if p == '/missing.gif':
            SEEN.append((self.headers.get('Host', ''), p, self.headers.get('Referer'))); self.send_response(404); self.end_headers(); return
        body = PAGES.get(p)
        if body: body = body.replace('{UID}', '99999' if 'u=2' in self.path else '12345')
        self.send_response(200 if body else 404)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        if 'csp=1' in self.path: self.send_header('Content-Security-Policy', "img-src 'self' data:")
        self.end_headers()
        self.wfile.write(('<!doctype html><title>%s | Schoology</title><body style="margin:0;font:14px Arial">%s</body>' % (p, body or 'not found')).encode())
    def log_message(self, *a): pass

def start_server():
    d = tempfile.mkdtemp()
    subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', d + '/k.pem', '-out', d + '/c.pem', '-days', '2', '-subj', '/CN=test.schoology.com'], check=True, capture_output=True)
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORT), H)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(d + '/c.pem', d + '/k.pem')
    srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv

start_server()
EXT = sys.argv[1]; OUT = sys.argv[2]
BASE = 'https://test.schoology.com:%d' % PORT
results = []
def check(name, ok, detail=''):
    results.append((name, bool(ok), detail)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)
c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']
    check('the packaged extension loads with the expected id', ext == 'dnbacdgjknkfkiokddeebkfkaeeblbdd' or 'key' not in json.load(open(EXT + '/manifest.json')), ext)      # the store's copy has no key: Chrome names it after its folder
    time.sleep(1.5)
    def targets(): return c.send('Target.getTargets')['targetInfos']
    sw = next((t for t in targets() if t['type'] == 'service_worker' and ext in t['url']), None)
    check('the background service worker is running', sw is not None)
    s_sw = c.attach(sw['targetId'])
    man = c.ev(s_sw, 'JSON.stringify(chrome.runtime.getManifest())')
    man = json.loads(man)
    check('manifest version matches version.json', (man['version'], man['version_name']) == (VER['extension']['public'], VER['extension']['public']), (man['version'], man['version_name']))
    perms = c.ev(s_sw, 'chrome.permissions.getAll().then(p=>JSON.stringify(p))')
    perms = json.loads(perms)
    check('granted permissions are only storage, offscreen, alarms, scripting and Schoology', sorted(set(perms['permissions']) - ({'unlimitedStorage'} if 'key' not in json.load(open(os.path.join(EXT, 'manifest.json'))) else set())) == ['alarms', 'offscreen', 'scripting', 'storage'] and all(o.startswith('https://*.schoology.com/') for o in perms['origins']), perms)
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
        for label in ['Agree and continue', 'Next', 'Finish', 'Done', 'Start using Nexus', 'Get started']:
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
    home = c.ev(s, "(()=>{const R=document.getElementById('nexus-ext-workspace').shadowRoot;return [!!R.querySelector('.today'), R.querySelectorAll('.coursestrip article.ccard').length]})()")
    check('a new install opens on Home with both courses', home == [True, 2], home)
    c.shot(s, OUT + '/e2e-3a-dayline.png')
    cur = storage('nx:settings'); cur['dashboard'] = {**cur['dashboard'], 'layout': 'courses'}
    c.ev(s_sw, "chrome.storage.local.set({'nx:settings': %s}).then(()=>1)" % json.dumps(cur)); time.sleep(1.5)
    cards = c.ev(s, "document.getElementById('nexus-ext-workspace').shadowRoot.querySelectorAll('article.ccard').length")
    check('dashboard shows both course cards', cards == 2, cards)
    check('no literal null/undefined in the workspace', not c.ev(s, "/\\b(null|undefined)\\b/.test(document.getElementById('nexus-ext-workspace').shadowRoot.textContent)"))
    check("Schoology's own header stays and the native feed is hidden reversibly", c.ev(s, "!document.getElementById('header').hasAttribute('data-nx-hidden') && document.getElementById('body').hasAttribute('data-nx-hidden')"))
    c.shot(s, OUT + '/e2e-3-redesigned-dashboard.png')
    # a packaged pixel-art cover must load inside a Schoology page, which needs the one web-accessible folder
    scope = storage('nx:scope')
    key = ['nx:data:' + scope] if scope else []
    data = (storage(key[0]) if key else {}) or {'v': 1}
    cid = '101'
    if key:
        had = data.get('courses', {}).get(cid)
        data.setdefault('courses', {})[cid] = {**(had or {}), 'cover': 'lib:px-aurora'}
        c.ev(s_sw, "chrome.storage.local.set(%s).then(()=>1)" % json.dumps({key[0]: data})); time.sleep(2)
        loaded = c.ev(s, "[...document.getElementById('nexus-ext-workspace').shadowRoot.querySelectorAll('article.ccard .cover img')].filter(i=>i.src.includes('/media/pixel/aurora.')).map(i=>i.complete&&i.naturalWidth)")
        check('a packaged GIF cover loads on the Schoology page', loaded == [160], loaded)
        data['courses'][cid] = had or {}; c.ev(s_sw, "chrome.storage.local.set(%s).then(()=>1)" % json.dumps({key[0]: data})); time.sleep(1.5)
    else:
        check('a packaged GIF cover loads on the Schoology page', False, 'no account yet')
    # theme via popup dot
    check('popup: theme dot works', c.ev(ps, "(()=>{const b=document.querySelector('.themedot[aria-label=\"Theme Nexus Midnight\"]');if(!b)return false;b.click();return true})()")); time.sleep(2)
    check('theme applied to the page', c.ev(s, "document.documentElement.getAttribute('data-nexus-theme')") == 'midnight')
    c.shot(s, OUT + '/e2e-4-midnight.png')
    # ---- course covers through the real editor (shadow DOM), with a real animated GIF
    animpath = os.path.join(tempfile.mkdtemp(), 'anim.gif'); open(animpath, 'wb').write(ANIM)
    WS = "document.getElementById('nexus-ext-workspace').shadowRoot"
    def wsq(expr): return c.ev(s, "(()=>{const R=%s; %s})()" % (WS, expr))
    def card_rect(i=0):
        return json.loads(wsq("const r=R.querySelectorAll('article.ccard .cover')[%d].getBoundingClientRect();return JSON.stringify({x:r.x,y:r.y,width:r.width,height:r.height})" % i))
    def frames(n=14, gap=0.06, i=0):
        c.send('Target.activateTarget', {'targetId': tid}); time.sleep(0.4)
        r = card_rect(i); out = []
        # Compare the inside of the cover: the rounded edge is anti-aliased and can differ by one color level between captures when the card
        # sits on a fractional pixel, which is rendering noise, while an animated picture changes the whole inside.
        r = {'x': r['x'] + 12, 'y': r['y'] + 12, 'width': r['width'] - 24, 'height': r['height'] - 24}
        for _ in range(n):
            out.append(c.send('Page.captureScreenshot', {'format': 'png', 'clip': {**{k: r[k] for k in ('x', 'y', 'width', 'height')}, 'scale': 0.2}}, s)['data']); time.sleep(gap * (0.4 + (len(out) * 0.37) % 1.3))
        return out
    def press(label, root='R'): return wsq("const b=[...%s.querySelectorAll('button')].find(x=>x.textContent.trim()==='%s');if(!b)return false;b.click();return true" % (root, label))
    def setfile(path):
        w = c.frame(s, 'workspace'); oid = c.send('Runtime.evaluate', {'expression': "document.querySelector('[role=dialog] input[type=file]')"}, w)['result']['objectId']
        c.send('DOM.setFileInputFiles', {'files': [path], 'objectId': oid}, w)
    c.ev(s_sw, "chrome.storage.local.set({'nx:settings': Object.assign({}, (await chrome.storage.local.get('nx:settings'))['nx:settings'])}).then(()=>1)") if False else None
    check('the card has an edit-cover button', wsq("return !!R.querySelector('article.ccard .photobtn')"))
    wsq("R.querySelector('article.ccard .photobtn').click();return true"); time.sleep(0.8)
    check('the editor opens with a file area, a link field and a preview', wsq("return !!R.querySelector('[role=dialog] .dropzone') && !!R.querySelector('[role=dialog] input[type=url]') && !!R.querySelector('[role=dialog] .cpreview .ccard')"))
    c.shot(s, OUT + '/e2e-4a-editor.png')
    setfile(animpath); time.sleep(1.5)
    check('a chosen animated GIF is previewed before anything is saved', wsq("return !!R.querySelector('[role=dialog] .cpreview img')") and not [k for k in json.loads(c.ev(s_sw, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r)))")) if k.startswith('nx:img:')])
    check('Save stores it as a separate asset, not inside the account data', press("Save", "R.querySelector('[role=dialog]')") and (time.sleep(1.5) or True))
    allkeys = json.loads(c.ev(s_sw, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r)))"))
    imgkeys = [k for k in allkeys if k.startswith('nx:img:')]
    datakey = [k for k in allkeys if k.startswith('nx:data:')][0]
    dcover = storage(datakey)['courses']['101']['cover']
    asset = storage(imgkeys[0]) if imgkeys else ''
    check('the account data holds only a short reference; the picture is its own key, byte for byte', len(imgkeys) == 1 and dcover.startswith('asset:') and asset.startswith('data:image/gif;base64,') and base64.b64decode(asset.split(',')[1]) == ANIM, (imgkeys, dcover[:20]))
    check('on the card it plays by itself', len(set(frames())) >= 2)
    c.ev(ps, "chrome.runtime.sendMessage({type:'nxSettings', patch:{images:{animate:'hover'}}}).then(r=>JSON.stringify(r))"); time.sleep(2)
    still = len(set(frames())); check('asked to wait, on the card the picture waits on its first frame', still == 1 and wsq("return !!R.querySelector('article.ccard .cover .cimg canvas')"), still)
    wsq("const k=R.querySelector('article.ccard .cover .cimg').closest('.ccard');k.dispatchEvent(new PointerEvent('pointerenter'));return true"); time.sleep(0.6)
    check('pointed at, the card shows the picture as an <img> with no referrer policy leak', wsq("const i=R.querySelector('article.ccard .cover .cimg img');return !!i && i.naturalWidth>0 && i.getAttribute('referrerpolicy')==='no-referrer'"))
    fr = frames(); distinct = len(set(fr))
    check('pointed at, it is really animating (successive screenshots change)', distinct >= 2, (distinct, wsq("return R.querySelector('article.ccard .cover .cimg').dataset.state"), c.ev(s, "matchMedia('(prefers-reduced-motion: reduce)').matches")))
    c.shot(s, OUT + '/e2e-4b-gif-cover.png')
    # animation preference: Never shows a still picture
    c.ev(ps, "chrome.runtime.sendMessage({type:'nxSettings', patch:{images:{animate:'never'}}}).then(r=>JSON.stringify(r))"); time.sleep(2)
    fr2 = frames()
    check('animation “never” shows a still picture (screenshots identical, canvas used)', len(set(fr2)) == 1 and wsq("return R.querySelector('article.ccard .cover .cimg').dataset.state") == 'still', (len(set(fr2)), wsq("return R.querySelector('article.ccard .cover .cimg').dataset.state")))
    c.ev(ps, "chrome.runtime.sendMessage({type:'nxSettings', patch:{images:{animate:'always'}}}).then(r=>JSON.stringify(r))"); time.sleep(2)
    check('animation “always” plays again', len(set(frames())) >= 2)
    # a linked picture: consent first, no request before it, no referrer, then shown and animating
    IMG = 'https://images.cdn-nexus-test.com:%d/anim.gif' % PORT
    wsq("R.querySelector('article.ccard .photobtn').click();return true"); time.sleep(0.8)
    c.ev(s, "(()=>{const R=%s;const i=R.querySelector('[role=dialog] input[type=url]');const set=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;set.call(i,%s);i.dispatchEvent(new Event('input',{bubbles:true}));return true})()" % (WS, json.dumps(IMG)))
    press('Check link', "R.querySelector('[role=dialog]')"); time.sleep(1)
    check('before consent: the editor asks, and the image host was not contacted', 'Allow pictures from the internet' in wsq("return R.querySelector('[role=dialog]').textContent") and not [x for x in SEEN if 'images.cdn' in x[0]], SEEN)
    check('pictures from the internet are still off in settings', storage('nx:settings')['images']['remote'] is False)
    press('Allow and check the link', "R.querySelector('[role=dialog]')"); time.sleep(2.5)
    check('after consent the link loads and the preview shows it', 'Loaded from images.cdn-nexus-test.com' in wsq("return R.querySelector('[role=dialog]').textContent"), wsq("return R.querySelector('[role=dialog]').textContent.slice(0,400)"))
    check('the image host saw the request without a Referer header', SEEN and all(x[2] is None for x in SEEN if 'images.cdn' in x[0]) and any('images.cdn' in x[0] for x in SEEN), SEEN)
    press('Save', "R.querySelector('[role=dialog]')"); time.sleep(1.5)
    check('the link is saved as the cover (only the address is stored) and the uploaded picture it replaced is kept, in Your pictures', storage(datakey)['courses']['101']['cover'] == IMG and len(storage(datakey)['pictures']) == 1 and len([k for k in json.loads(c.ev(s_sw, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r)))")) if k.startswith('nx:img:')]) == 1)
    check('the linked picture is displayed and animating', wsq("const i=R.querySelector('article.ccard .cover .cimg img');return !!i && i.naturalWidth>0") and len(set(frames())) >= 2)
    c.shot(s, OUT + '/e2e-4c-linked-cover.png')
    n_before = len(SEEN)
    c.ev(ps, "chrome.runtime.sendMessage({type:'nxSettings', patch:{images:{remote:false}}}).then(r=>JSON.stringify(r))"); time.sleep(2.5)
    check('turning internet pictures off removes the picture, keeps the link, and loads nothing more', wsq("return !R.querySelector('article.ccard .cover .cimg img')") and storage(datakey)['courses']['101']['cover'] == IMG and len(SEEN) == n_before, (n_before, len(SEEN)))
    c.ev(ps, "chrome.runtime.sendMessage({type:'nxSettings', patch:{images:{remote:true}}}).then(r=>JSON.stringify(r))"); time.sleep(2.5)
    # a link that does not load: the old cover is kept
    wsq("R.querySelector('article.ccard .photobtn').click();return true"); time.sleep(0.8)
    c.ev(s, "(()=>{const R=%s;const i=R.querySelector('[role=dialog] input[type=url]');const set=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;set.call(i,'https://images.cdn-nexus-test.com:%d/missing.gif');i.dispatchEvent(new Event('input',{bubbles:true}));return true})()" % (WS, PORT))
    press('Check link', "R.querySelector('[role=dialog]')"); time.sleep(2.5)
    txt = wsq("return R.querySelector('[role=dialog]').textContent")
    check('a link that fails says so, offers the file route, and Save keeps the working picture', 'didn’t load' in txt and 'choosing the file' in txt and storage(datakey)['courses']['101']['cover'] == IMG, txt[-300:])
    press('Cancel', "R.querySelector('[role=dialog]')"); time.sleep(0.6)
    # share-page links are explained, not fetched
    wsq("R.querySelector('article.ccard .photobtn').click();return true"); time.sleep(0.8)
    c.ev(s, "(()=>{const R=%s;const i=R.querySelector('[role=dialog] input[type=url]');const set=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;set.call(i,'https://giphy.com/gifs/funny-abc123');i.dispatchEvent(new Event('input',{bubbles:true}));return true})()" % WS)
    n2 = len(SEEN); press('Check link', "R.querySelector('[role=dialog]')"); time.sleep(0.8)
    check('a Giphy page link is explained with “Copy Image Address” and nothing is fetched', 'Copy Image Address' in wsq("return R.querySelector('[role=dialog]').textContent") and len(SEEN) == n2)
    press('Cancel', "R.querySelector('[role=dialog]')"); time.sleep(0.6)
    # restore the picture as a local GIF for the rest of the run
    wsq("R.querySelector('article.ccard .photobtn').click();return true"); time.sleep(0.8)
    setfile(animpath); time.sleep(1.2); press('Save', "R.querySelector('[role=dialog]')"); time.sleep(1.5)
    # a page whose own security policy forbids outside pictures: the card must fall back to its color, not break
    cur = storage(datakey); cur['courses']['101']['cover'] = IMG
    c.ev(s_sw, "chrome.storage.local.set({%s: %s}).then(()=>1)" % (json.dumps(datakey), json.dumps(cur))); time.sleep(1)
    ctid, cs = page(BASE + '/home?csp=1'); any(c.frame(cs, 'workspace') or time.sleep(.2) for _ in range(40)); time.sleep(2)
    cspstate = c.ev(cs, "(()=>{const w=document.getElementById('nexus-ext-workspace').shadowRoot;if(!w)return 'no workspace';const e=w.querySelector('article.ccard .cover .cimg');return e?e.dataset.state+(e.classList.contains('failed')?' failed':''):'no picture layer'})()")
    print('   info: linked picture on a page whose policy is img-src self data ->', cspstate, flush=True)
    check('on a page whose own policy says img-src self data: the dashboard still works (Chrome did not apply that policy to the extension’s picture: %s)' % cspstate, 'nexus-ext-workspace' in parts(cs) and c.ev(cs, "document.getElementById('nexus-ext-workspace').shadowRoot.querySelectorAll('article.ccard').length") == 2, cspstate)
    c.send('Target.closeTarget', {'targetId': ctid})
    cur['courses']['101']['cover'] = ''
    c.ev(s_sw, "chrome.storage.local.set({%s: %s}).then(()=>1)" % (json.dumps(datakey), json.dumps(cur))); time.sleep(1)
    # rail navigation
    rail = lambda label: c.ev(s, "(()=>{const b=[...document.getElementById('nexus-ext-rail').shadowRoot.querySelectorAll('a,button')].find(x=>x.textContent.trim()==='%s');if(!b)return false;b.click();return true})()" % label)
    check('rail: Activity shows the native feed untouched', rail('Activity') and (time.sleep(1.5) or True) and c.ev(s, "document.getElementById('native-feed').offsetParent!==null && !document.getElementById('nexus-ext-workspace')"))
    c.shot(s, OUT + '/e2e-5-activity.png')
    check('rail: Assignments opens the assignment screen', rail('Home') and (time.sleep(1) or True) and rail('Assignments') and (time.sleep(1.5) or True) and 'Cell lab' in c.ev(s, "document.getElementById('nexus-ext-workspace').shadowRoot.textContent"))
    c.shot(s, OUT + '/e2e-6-assignments.png')
    check('rail: Feedback opens the form', rail('Feedback') and (time.sleep(2) or True) and c.ev(s, "!!document.getElementById('nexus-ext-workspace').shadowRoot.querySelector('.modal textarea')")); c.shot(s, OUT + '/e2e-6b-feedback.png')
    c.ev(s, "(()=>{const b=[...document.getElementById('nexus-ext-workspace').shadowRoot.querySelectorAll('.modal button')].find(x=>/^(Cancel|Close)$/.test(x.textContent.trim()||x.getAttribute('aria-label')));if(b)b.click()})()"); time.sleep(.5)
    check('Cancel brings the side bar back at once', c.ev(s, "!document.documentElement.hasAttribute('data-nexus-over')") and not c.ev(s, "!!document.getElementById('nexus-ext-workspace').shadowRoot.querySelector('.modal')"))
    # original
    check('Appearance: Show original restores Schoology exactly', c.ev(s, "location.hash='#nexus/settings?'+encodeURIComponent(JSON.stringify({tab:'appearance'})),1") and (time.sleep(2.5) or True) and c.ev(s, "(()=>{const b=[...document.getElementById('nexus-ext-workspace').shadowRoot.querySelectorAll('button')].find(x=>x.textContent.trim()==='Show original Schoology');if(!b)return false;b.click();return true})()") and (time.sleep(1.5) or True) and json.loads(parts(s)) == ['nexus-ext-pill'] and c.ev(s, "document.querySelectorAll('[data-nx-hidden]').length") == 0 and c.ev(s, "!document.documentElement.hasAttribute('data-nexus-mode')"))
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
    # ---- performance: many animated covers, repeated customisation, storage growth
    c.send('Target.activateTarget', {'targetId': tid})
    cur = storage(datakey)
    many = {'nx:settings': storage('nx:settings')}
    many['courses'] = [{'id': str(200 + i), 'name': 'Course %d' % i, 'listed': True} for i in range(12)]
    c.ev(s_sw, "chrome.storage.local.set(%s).then(()=>1)" % json.dumps({'courses': many['courses']}))
    ext_app_tid, apx = page('chrome-extension://%s/src/app/app.html' % ext)
    for i in range(12):
        c.ev(apx, "chrome.runtime.sendMessage({type:'nxCover', id:'%d', change:{kind:'data', dataUrl:%s}}).then(r=>JSON.stringify(r))" % (200 + i, json.dumps('data:image/gif;base64,' + base64.b64encode(ANIM).decode())))
    time.sleep(1.5)
    imgkeys = [k for k in json.loads(c.ev(s_sw, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r)))")) if k.startswith('nx:img:')]
    check('twelve covers with the same GIF are stored once', len(imgkeys) == 1, imgkeys)
    bytes0 = c.ev(s_sw, "chrome.storage.local.getBytesInUse(null)")
    t0 = time.time(); c.send('Page.reload', session=s); 
    for _ in range(60):
        n = c.ev(s, "(()=>{const w=document.getElementById('nexus-ext-workspace').shadowRoot;return w?w.querySelectorAll('article.ccard .cimg img').length:0})()")
        if n >= 12: break
        time.sleep(0.1)
    dash_ms = int((time.time() - t0) * 1000)
    c.send('Performance.enable', session=s); m = {x['name']: x['value'] for x in c.send('Performance.getMetrics', session=s)['metrics']}
    print('   info: dashboard with 12 animated covers: %d cards drawn %d ms after reload; JS heap %.1f MB, DOM nodes %d, storage %d bytes' % (n, dash_ms, m.get('JSHeapUsedSize', 0) / 1048576, m.get('Nodes', 0), bytes0), flush=True)
    check('a dashboard with twelve animated covers draws them all', n >= 12, n)
    for i in range(20):
        c.ev(apx, "chrome.runtime.sendMessage({type:'nxCover', id:'200', change:{kind:'keep', style:{zoom:%s}}}).then(r=>1)" % (1 + (i % 10) / 10))
    bytes1 = c.ev(s_sw, "chrome.storage.local.getBytesInUse(null)")
    check('repeating customisation twenty times does not grow storage', abs(bytes1 - bytes0) < 2000, (bytes0, bytes1))
    t1 = time.time(); c.ev(ps, "chrome.runtime.sendMessage({type:'nxSettings', patch:{themeId:'ocean'}}).then(r=>1)")
    for _ in range(40):
        if c.ev(s, "document.documentElement.getAttribute('data-nexus-theme')") == 'ocean': break
        time.sleep(0.05)
    print('   info: theme switch took about %d ms with the animated covers on screen' % int((time.time() - t1) * 1000), flush=True)
    c.send('Target.closeTarget', {'targetId': ext_app_tid})
    cur_ = storage('nx:settings')
    # app page
    app_tid, ap = page('chrome-extension://%s/src/app/app.html' % ext)
    check('extension page (Open Nexus) renders the dashboard', 'AP Biology' in c.ev(ap, "document.body.innerText") or 'Dashboard' in c.ev(ap, "document.body.innerText"))
    c.shot(ap, OUT + '/e2e-8-app.png')
    # V1.2.0: Grades workspace in the packaged extension (an old GPA address lands in it; letter-only grades stay letters)
    sw_ = lambda: c.ev(ap, "document.body.innerText")
    goto = lambda h: (c.send('Page.navigate', {'url': 'chrome-extension://%s/src/app/app.html%s' % (ext, h)}, session=ap), time.sleep(3))
    goto('#gpa')
    t_gpa = sw_()
    check('packaged: the old GPA address opens Grades › GPA, weighting off, not called official', 'Grades' in t_gpa and 'GPA (calculated)' in t_gpa and 'Weighted GPA (calculated)' not in t_gpa, t_gpa[:200])
    c.shot(ap, OUT + '/e2e-8b-grades-gpa.png')
    goto('#grades?' + '%7B%22tab%22%3A%22course%22%7D')
    c.shot(ap, OUT + '/e2e-8c-grades-course.png')
    goto('#grades?' + '%7B%22tab%22%3A%22scales%22%7D')
    check('packaged: the scales screen says presets are not the school policy', 'Change these to match your' in sw_(), sw_()[:200])
    c.shot(ap, OUT + '/e2e-8d-scales.png')
    goto('')
    # refresh from popup
    c.ev(ps, clickp % 'Refresh'); time.sleep(8)
    ls = storage('lastSync'); sync = storage('sync')
    check('Refresh against a page with no courses ends cleanly (no hang, no crash)', not (sync and sync.get('running')), (ls, sync))
    # persistence across reload
    c.send('Page.reload', session=s); time.sleep(3)
    for _ in range(12):      # a busy computer takes its time
        if 'nexus-ext-workspace' in parts(s): break
        time.sleep(1)
    check('settings persist across a page reload (Redesigned dashboard returns)', 'nexus-ext-workspace' in parts(s))
    # Desk pages work with the link off
    dtid, d = page('chrome-extension://%s/src/desk.html' % ext)
    dtext = c.ev(d, "document.body.innerText")
    check('the Nexus Desk sync page opens without errors when the link is off', len(dtext) > 20 and 'undefined' not in dtext and 'TypeError' not in dtext, dtext[:200])
    c.shot(d, OUT + '/e2e-9-desk-off.png')
    # account switch: a different signed-in account must not see the first account's courses or assignments
    btid, b = page(BASE + '/home?u=2')
    wtext = c.ev(b, "document.getElementById('nexus-ext-workspace')?.shadowRoot?.textContent||''")
    check('a different Schoology account sees none of the first account\'s courses or assignments', 'AP Biology' not in wtext and 'Cell lab' not in wtext and 'Essay draft' not in wtext, wtext[:200])
    check('and gets a clean, honest empty dashboard (the earlier list was cleared on the switch)', 'Nothing collected yet' in wtext or 'Your courses show up here' in wtext or 'different Schoology account' in wtext or 'cannot tell' in wtext, wtext[:200])
    c.shot(b, OUT + '/e2e-10-other-account.png')
    # no native messaging was ever requested
    check('the Desk link stays off by default', storage('nx:settings')['features']['desk'] is False)
finally:
    c.close()
fails = [r for r in results if not r[1]]
print('RESULT: %d checks, %d failures' % (len(results), len(fails)))
sys.exit(1 if fails else 0)
