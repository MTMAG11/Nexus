#!/usr/bin/env python3
"""Feedback from the student to the dashboard, with invented words only: the store's package in a real Chrome, the website's form, the service of Cloud/ on this
computer as the first public release has it (accounts, sync and community closed), and the owner's dashboard. Needs `npm ci` in Cloud/. Usage: tests/e2e/feedback.py [folder for pictures]"""
import glob, http.server, json, os, shutil, socketserver, subprocess, sys, tempfile, threading, time, urllib.error, urllib.request, zipfile
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE]
from cdp import CDP
ROOT = os.path.abspath(HERE + '/../..'); OUT = sys.argv[1] if len(sys.argv) > 1 else ''; API = 'http://localhost:8787'; ADMIN = 'http://localhost:8788'; REAL = 'https://nexus-api.nexusdesk-dev.workers.dev'
checks = failures = 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
# The package as it would be uploaded; only the one address is another, in the two places that name it.
subprocess.run(['bash', 'scripts/package.sh', '--store'], cwd=ROOT, check=True, stdout=subprocess.DEVNULL); pkg = os.path.join(tempfile.mkdtemp(), 'x'); zipfile.ZipFile(glob.glob(ROOT + '/build/nexus-extension-*-store.zip')[0]).extractall(pkg)
for f in ('manifest.json', 'src/core/service.js'):
    t = open(pkg + '/' + f, encoding='utf8').read(); check('the address stands in ' + f, t.count(REAL), 1); open(pkg + '/' + f, 'w', encoding='utf8').write(t.replace(REAL, API))
subprocess.run([sys.executable, '-I', '-B', 'Website/build.py', '--feedback=' + API, '--turnstile='], cwd=ROOT + '/..', check=True, stdout=subprocess.DEVNULL)
class Files(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=ROOT + '/../Website/site')
    def log_message(self, *a): pass
site = http.server.ThreadingHTTPServer(('127.0.0.1', 8091), Files); threading.Thread(target=site.serve_forever, daemon=True).start()
asked = []; code = [502]
class Broken(http.server.BaseHTTPRequestHandler):      # stands where the service should be, counts who comes, and has nothing useful to say
    def do(self): asked.append(self.command + ' ' + self.path); self.send_response(code[0]); self.send_header('Access-Control-Allow-Origin', '*'); self.end_headers(); self.wfile.write(b'<html>This site is blocked</html>')
    do_GET = do_POST = do_OPTIONS = do
    def log_message(self, *a): pass
socketserver.TCPServer.allow_reuse_address = True; dead = http.server.ThreadingHTTPServer(('localhost', 8787), Broken); threading.Thread(target=dead.serve_forever, daemon=True).start()
srv = None
def ask(word): srv.stdin.write(word + '\n'); srv.stdin.flush(); return srv.stdout.readline().strip()
def arrived(): return json.loads(ask('feedback'))
def http_(url, method='GET', body=None, **h):
    try: r = urllib.request.urlopen(urllib.request.Request(url, None if body is None else json.dumps(body).encode(), {'content-type': 'application/json', **{k.replace('_', '-'): v for k, v in h.items()}}, method=method)); return r.status, r.read().decode()
    except urllib.error.HTTPError as e: return e.code, e.read().decode()
class Tab:
    def __init__(self, c, url, w=1280, h=900): self.c = c; self.s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=self.s); c.send('Emulation.setFocusEmulationEnabled', {'enabled': True}, self.s); self.size(w, h); self.go(url)
    def go(self, url): self.c.send('Page.navigate', {'url': url}, session=self.s); time.sleep(.6)
    def size(self, w, h): self.c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': h, 'deviceScaleFactor': 1, 'mobile': False}, self.s)
    def js(self, x): return self.c.ev(self.s, x)
    def until(self, x, limit=12):
        end = time.time() + limit
        while time.time() < end:
            try:
                if self.js('!!(%s)' % x): return True
            except RuntimeError: pass
            time.sleep(.1)
        return False
    def has(self, t, limit=12): return self.until('document.body.innerText.includes(%s)' % json.dumps(t), limit)
    def press(self, t, where='body'): return self.js("(()=>{const b=[...document.querySelectorAll('%s button')].find((x)=>x.offsetParent&&x.textContent.trim()===%s);if(!b||b.disabled)return false;b.focus();b.click();return true})()" % (where, json.dumps(t)))
    def fill(self, css, v): return self.js("(()=>{const i=document.querySelector(%s);i.value=%s;for(const t of ['input','change'])i.dispatchEvent(new Event(t,{bubbles:true}))})()" % (json.dumps(css), json.dumps(v)))
    def tick(self, css): return self.js("(()=>{const i=document.querySelector(%s);if(!i)return false;i.click();return i.checked})()" % json.dumps(css))
    def shot(self, name):
        if OUT: time.sleep(.5); self.c.shot(self.s, os.path.join(OUT, 'feedback-%s.png' % name))
c = c2 = None; FORM = '.modal.svc'; say = "document.querySelector('.modal.svc [role=alert]')?.textContent||''"
try:
    c = CDP(tempfile.mkdtemp()); ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; sw = c.worker(ext); now = int(time.time() * 1000); put = lambda v: c.ev(sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(v)); c.vouch = True
    put({'items': {}, 'courses': [{'id': '77001', 'name': 'Biology', 'section': '1'}], 'origin': 'https://demo.schoology.com', 'nx:scope': 'demo.schoology.com|4242', 'lastSync': {'at': now, 'status': 'done', 'mode': 'quick', 'new': 0, 'changed': 0, 'unchanged': 0}, 'autoAt': now, 'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': 'nexus-light'}})
    page = 'chrome-extension://%s/src/app/app.html' % ext; a = Tab(c, page + '#calendar'); check('Nexus is there', a.until("document.querySelector('.nx .main')"))
    # ---- before anything is sent
    a.js("Promise.reject(Object.assign(new TypeError('secret Biology 4242'),{}));0"); time.sleep(.2)
    a.js("setTimeout(()=>{NexusKit.make(null).h('a')},0);0"); time.sleep(.2); a.js("location.hash='settings?'+encodeURIComponent(JSON.stringify({tab:'about'}));0"); check('feedback is offered, no account is', [a.has('Send feedback'), a.has('Devices', 1), a.has('Community', 1)], [True, False, False]); a.shot('about')
    a.press('Send feedback'); check('the form opens', a.until("document.querySelector('.modal.svc textarea')")); a.until("/macOS \\d|Windows|Linux/.test(document.querySelector('.modal.svc').innerText)", 5)
    check('it knows where the student was', a.js("document.querySelector('.modal.svc select').value"), 'calendar'); check('it says what goes along', a.js("/Sent with it: Nexus 1\\.\\d.*Chrom.*the time/.test(document.querySelector('.modal.svc').innerText)")); check('opening it asked nobody', asked, [])
    a.press('Send', FORM); check('empty is not sent', a.js(say), 'Write a few words first.')
    a.fill(FORM + ' textarea', 'The week is empty on Mondays. Write to me: sam.student@example.org or 555-010-4477.'); a.press('Send', FORM); check('what is private is taken out first, and shown', [a.js(say).startswith('Something private'), a.js("document.querySelector('.modal.svc textarea').value")], [True, 'The week is empty on Mondays. Write to me: [email removed] or [number removed].']); check('still nobody was asked', asked, [])
    a.fill(FORM + ' textarea', 'The week is empty on Mondays.'); check('there is no place for a picture', a.js("document.querySelectorAll('.modal.svc input[type=file],.modal.svc img').length"), 0)
    a.fill(FORM + ' input[type=email]', 'not an address'); a.press('Send', FORM); check('an address must be one', a.js(say).startswith('That doesn’t look like')); a.fill(FORM + ' input[type=email]', 'sam@example.org'); a.press('Send', FORM); check('and goes only after a yes', a.js(say).startswith('Tick the box under your address')); a.js("[...document.querySelectorAll('.modal.svc .check')].find((x)=>/this address/.test(x.textContent)).querySelector('input').click()"); a.shot('form')
    # ---- the service fails
    a.press('Send', FORM); check('a broken service: said so, nothing lost', [a.until("/^Not sent\\./.test(%s)" % say), a.js("document.querySelector('.modal.svc textarea').value"), len(asked) > 0], [True, 'The week is empty on Mondays.', True]); a.shot('failed')
    for n in (403, 200): code[0] = n; a.press('Try again', FORM); check('a network that puts a page of its own there (%d) is not taken for an answer' % n, a.until("/Couldn’t reach Nexus/.test(%s)&&!document.querySelector('.modal.svc textarea').disabled" % say))
    # The page is closed, and opened again: what was not sent is still there, for this student and nobody else.
    here = page + '#settings?' + '%7B%22tab%22%3A%22about%22%7D'; box_ = "document.querySelector('.modal.svc textarea')?.value"; n = len(asked); a.go('about:blank'); a.go(here); a.has('Send feedback'); a.press('Send feedback'); check('closed and opened again, it is still there and says so', [a.until(box_ + "==='The week is empty on Mondays.'"), a.has('Not sent yet.', 3), a.js("document.querySelector('.modal.svc input[type=email]').value")], [True, True, 'sam@example.org'])
    put({'nx:scope': 'demo.schoology.com|5151'}); a.go('about:blank'); a.go(here); a.has('Send feedback'); a.press('Send feedback'); a.until(box_ + "!==undefined"); time.sleep(1); check('another student finds an empty form', a.js(box_), ''); check('it lies under its own account', c.ev(sw, "chrome.storage.local.get(null).then((all)=>Object.keys(all).filter((k)=>k.startsWith('nx:draft:')).join())"), 'nx:draft:demo.schoology.com|4242')
    put({'nx:scope': 'demo.schoology.com|4242'}); a.go('about:blank'); a.go(here); a.has('Send feedback'); a.js("setTimeout(()=>{NexusKit.make(null).h('a')},0);0"); time.sleep(.2); a.press('Send feedback'); a.until(box_ + "==='The week is empty on Mondays.'"); check('none of this asked the service', len(asked), n); a.js("[...document.querySelectorAll('.modal.svc .check')].find((x)=>/this address/.test(x.textContent)).querySelector('input').click()"); a.press('Send', FORM); a.until("/^Not sent/.test(%s)" % say)
    dead.shutdown(); dead.server_close(); a.press('Try again', FORM); check('no service at all: the same', a.until("/Couldn’t reach Nexus/.test(%s)" % say)); srv = subprocess.Popen(['node', 'test/serve.mjs', '--launch'], cwd=ROOT + '/../Cloud', stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True); check('the service is up', srv.stdout.readline().strip(), 'ready')
    ask('switch feedback off'); a.press('Try again', FORM); check('switched off: said so', a.until("/^Not sent\\./.test(%s)&&!/Couldn’t reach/.test(%s)" % (say, say))); ask('switch feedback on')
    a.press('Try again', FORM); check('then it arrives', a.until("document.querySelector('.modal.svc').innerText.includes('It arrived')")); a.shot('sent'); a.press('Done', FORM); got = arrived(); f = got[0]
    check('what was sent is no longer kept as unsent', c.ev(sw, "chrome.storage.local.get(null).then((r)=>Object.keys(r).filter((k)=>k.startsWith('nx:draft:')).length)"), 0); check('once, with what was shown', [len(got), f['kind'], f['product'], f['area'], f['contact'], f['text'], f['version'].count('.')], [1, 'bug', 'extension', 'calendar', 'sam@example.org', 'The week is empty on Mondays.', 2]); check('browser and system', ['Chrom' in json.dumps(f['about']) or 'Headless' in json.dumps(f['about']), bool(f['platform'])], [True, True])
    check('the error is a place in Nexus, without its words', ['Error in ' in f['error'] and '.js:' in f['error'], 'secret' in f['error']], [True, False]); check('no set-up without a tick', sorted(json.loads(f['about'])), ['browser']); check('nothing of the student', [w for w in ('4242', 'demo.schoology', 'Biology', '77001') if w in json.dumps(got)], [])
    check('it is listed here', a.has('The week is empty on Mondays.'))
    # ---- another student on the same browser
    put({'nx:scope': 'demo.schoology.com|5151'}); a.go('about:blank'); a.go(page + '#settings?' + '%7B%22tab%22%3A%22about%22%7D'); a.has('Send feedback'); time.sleep(.5); check('another student does not see it', [a.has('The week is empty', 1), a.js("chrome.runtime.sendMessage({type:'nxFeedback',action:'list'}).then((r)=>r.items.length)")], [False, 0]); put({'nx:scope': 'demo.schoology.com|4242'})
    # ---- the website
    w = Tab(c, 'http://localhost:8091/feedback.html'); check('the website has the form', w.has('Sent with it:')); w.press('Send'); check('empty is not sent there either', w.has('Write a few words first.')); w.shot('website')
    evil = '<img src=x onerror="document.title=\'owned\'"><script>document.title="owned"</script> \'); DROP TABLE feedback;-- {{7*7}} javascript:alert(1)'; w.fill('#text', evil); w.fill('#version', '1.5.0'); w.fill('#area', 'install'); w.js("document.querySelector('[name=kind][value=general]').click()"); ask('switch feedback off'); w.press('Send'); check('switched off: said so there too', w.has('Not sent.')); w.go('http://localhost:8091/feedback.html'); check('and a reload loses none of it', [w.js("document.querySelector('#text').value") == evil, w.js("document.querySelector('#area').value")], [True, 'install']); w.go('http://localhost:8091/privacy.html'); check('closed with the tab, not kept for the next one', w.js('localStorage.length'), 0); w.go('http://localhost:8091/feedback.html'); ask('switch feedback on'); w.press('Send'); check('it arrives from there', w.has('It arrived. Thank you.')); w.shot('website-sent'); g = arrived(); check('as it was written', [len(g), g[1]['product'], g[1]['kind'], g[1]['area'], g[1]['version'], g[1]['text'] == evil], [2, 'website', 'general', 'install', '1.5.0', True])
    w.go('http://localhost:8091/feedback.html'); w.fill('#text', 'the week is empty on mondays'); w.fill('#version', '1.5.0'); w.press('Send'); w.has('It arrived. Thank you.'); g = arrived(); check('the same words stand behind the first', [g[2]['lead'] == f['id'], g[0]['lead']], [True, ''])
    w.size(390, 844); w.go('http://localhost:8091/feedback.html'); check('it fits a phone', w.js('document.documentElement.scrollWidth<=innerWidth')); w.shot('website-phone')
    # ---- its code is the only way back to it
    n = len(arrived()); w.fill('#text', 'Please delete this one again.'); w.press('Send'); check('the website hands over a code', w.has('Keep this code')); code_ = w.js("document.querySelector('textarea.code[readonly]').value"); check('a whole one', [len(code_), len(arrived())], [76, n + 1]); w.shot('website-code'); kept = w.js("JSON.stringify([{...sessionStorage},{...localStorage},location.href])"); check('the page keeps it nowhere', code_[:32] in kept or code_[33:] in kept, False)
    w.go('http://localhost:8091/feedback.html'); w.js('window.confirm=()=>true;0'); w.fill('#code', 'x' + code_[1:-1]); w.press('Check for an answer'); check('half a code is refused here', w.has('not a whole code')); w.fill('#code', code_[:-1] + ('A' if code_[-1] != 'A' else 'B')); w.press('Delete the report'); check('a wrong one opens nothing', [w.has('no report with that code'), len(arrived())], [True, n + 1])
    w.fill('#code', code_); w.press('Check for an answer'); check('the right one finds it', w.has('No answer yet.')); w.press('Delete the report'); check('and deletes it', [w.has('It’s deleted.'), len(arrived())], [True, n])
    # ---- a report Nexus cannot keep in its list: the student gets the code instead
    k = Tab(c, page + '#settings?' + '%7B%22tab%22%3A%22about%22%7D'); k.has('Send feedback'); k.js("(()=>{const was=chrome.runtime.sendMessage.bind(chrome.runtime);chrome.runtime.sendMessage=(m,...r)=>m.type==='nxFeedback'&&m.action==='send'?r[0]({ok:true,id:m.item.id,kept:false,code:m.item.id+'.'+m.item.receipt}):was(m,...r)})();0"); k.press('Send feedback'); k.until("document.querySelector('.modal.svc textarea')"); time.sleep(.5); k.fill(FORM + ' textarea', 'Nobody knows who this is.'); k.press('Send', FORM)
    check('the code is shown, whole, with a way to copy and to save it', [k.has('keep this code'), k.js("/^[a-f0-9]{32}\\.[\\w-]{43}$/.test(document.querySelector('.modal.svc textarea[readonly]').value)"), k.js("[...document.querySelectorAll('.modal.svc button')].map((b)=>b.textContent).filter((t)=>/^(Copy|Save as a file|Done)$/.test(t))")], [True, True, ['Copy', 'Save as a file', 'Done']]); k.shot('code')
    # ---- what else may be asked, and by whom
    twice = {'id': 'cd' * 16, 'receipt': 'B' * 43, 'product': 'extension', 'kind': 'feature', 'text': 'A second clock.', 'version': '1.5.0'}; check('sent twice after a lost answer it is one', [http_(API + '/v1/feedback', 'POST', twice)[0], http_(API + '/v1/feedback', 'POST', twice)[0], len(arrived())], [201, 200, 4]); check('nobody else can take that number', http_(API + '/v1/feedback', 'POST', {**twice, 'receipt': 'C' * 43})[0], 409)
    check('nonsense is refused', [http_(API + '/v1/feedback', 'POST', {'product': 'extension', 'kind': 'x', 'text': 'Hello there'})[0], http_(API + '/v1/feedback', 'POST', {'product': 'extension', 'kind': 'bug', 'text': 'Hello there', 'pictures': ['data:image/png;base64,PHN2Zz4=']})[0]], [400, 400])
    check('accounts, community and sync do not exist', [http_(API + p, m, {} if m == 'POST' else None)[0] for p, m in (('/v1/accounts', 'POST'), ('/v1/themes', 'GET'), ('/v1/schedules', 'GET'), ('/v1/reports', 'POST'), ('/dav/x/y', 'GET'))], [404] * 5)
    check('the dashboard tells a stranger nothing', [http_(ADMIN + '/api/' + p)[0] for p in ('overview', 'feedback', 'feedback/' + f['id'], 'audit', 'service', 'keys')], [401] * 6); check('and does nothing for one', [http_(ADMIN + '/api/feedback/' + f['id'], m, {}, x_nexus_admin='1', origin=o)[0] for m, o in (('DELETE', ADMIN), ('PATCH', 'https://evil.example'))], [401, 403]); check('nor with an invented session', http_(ADMIN + '/api/overview', cookie='__Host-nexus=' + 'a' * 43 + '; nexus=' + 'a' * 43)[0], 401)
    # ---- the owner
    c2 = CDP(tempfile.mkdtemp()); o = Tab(c2, 'about:blank', 1440, 900); c2.send('WebAuthn.enable', session=o.s); c2.send('WebAuthn.addVirtualAuthenticator', {'options': {'protocol': 'ctap2', 'transport': 'internal', 'hasResidentKey': True, 'hasUserVerification': True, 'isUserVerified': True, 'automaticPresenceSimulation': True}}, session=o.s)
    o.go(ADMIN + '/'); o.until("document.querySelector('input[type=password]')"); o.js("window.confirm=()=>true;0"); o.fill('input[type=password]', 'wrong-word-for-this'); o.press('Add a passkey'); check('a wrong setup word opens nothing', [o.has('Overview', 2), http_(ADMIN + '/api/overview')[0]], [False, 401]); o.fill('input[type=password]', 'only-for-this-test-of-it'); o.press('Add a passkey'); check('the right one does', o.has('unresolved bugs')); o.shot('overview')
    o.js("location.hash='inbox?status=open'"); check('both ways lead to one inbox, repeats behind the first', [o.has('The week is empty on Mondays.'), o.until("document.querySelectorAll('.mails li').length===3"), o.has('+1')], [True] * 3); o.js("location.hash='inbox/%s?status=open'" % g[1]['id']); check('what was meant to break it is only words', [o.until("document.querySelector('.report .text')?.textContent===%s" % json.dumps(evil)), o.js('document.title').startswith('Inbox'), o.js("document.querySelectorAll('.text img,.text script,.mails img').length")], [True, True, 0])
    o.js("location.hash='inbox/%s?status=open'" % f['id']); check('the address is there', o.has('sam@example.org')); o.shot('report')
    a.go('about:blank'); a.go(here); a.press('Check for answers'); check('looked before there was an answer: none yet', a.has('No answer yet.')); looked = time.time()      # this look must not keep the answer from Home for long
    area = lambda head, text: o.js("(()=>{const t=[...document.querySelectorAll('.report section')].find((x)=>x.querySelector('h2')?.textContent===%s).querySelector('textarea');t.value=%s;t.dispatchEvent(new Event('input',{bubbles:true}))})()" % (json.dumps(head), json.dumps(text))); state = lambda: [x['status'] for x in arrived() if x['id'] == f['id'] or x['lead'] == f['id']]
    check('without an answer it can just be done', o.js("[...document.querySelectorAll('.report section button')].map((b)=>b.hidden?'':b.textContent).includes('Mark as done')")); area('Answer and finish', 'I am looking at it.'); o.js("document.querySelector('.more>summary').click()"); time.sleep(.3)
    o.js("(()=>{const s=[...document.querySelectorAll('.more .field')].find((x)=>x.textContent.startsWith('Priority')).querySelector('select');s.value='3';s.dispatchEvent(new Event('change'))})()"); check('what is being written outlives a change beside it', [o.until("document.querySelector('.report .tag.hot')"), o.js("document.querySelector('.report textarea').value")], [True, 'I am looking at it.']); o.shot('report-more')
    o.press('Only send the answer'); o.has('They see your answer'); time.sleep(.5); check('an answer alone closes nothing', 'done' in state(), False)
    area('Answer and finish', 'Fixed in the next version.'); o.shot('report-answer'); o.press('Send and mark done'); check('answered and done in one press, and the whole group with it', [o.has('Open it again'), state()], [True, ['done', 'done']]); o.shot('report-done')
    o.press('Open it again'); check('and it can be opened again', [o.has('Mark as done'), 'done' in state()], [True, False]); o.press('Mark as done'); o.has('Open it again'); area('Notes', 'It was the first day of the week.'); o.press('Add a note'); check('a note stays with it', o.until("document.querySelector('.notes')?.textContent.includes('first day of the week')"))
    time.sleep(max(0, 31 - (time.time() - looked))); a.go('about:blank'); a.go(page + '#home'); check('the answer stands at the top of Home', a.until("document.querySelector('.newline.reply')?.innerText.includes('Fixed in the next version.')")); a.shot('answer-home'); a.press('Got it'); check('seen, it goes', a.until("!document.querySelector('.newline.reply')"))
    a.go('about:blank'); a.go(page + '#home'); a.until("document.querySelector('.today')"); time.sleep(1); check('and stays away', a.js("!document.querySelector('.newline.reply')"))
    a.go('about:blank'); a.go(page + '#settings?' + '%7B%22tab%22%3A%22about%22%7D'); a.has('Check for answers'); a.press('Check for answers'); check('but when they ask', a.has('Fixed in the next version.')); a.shot('answer'); check('a note never reaches them', a.has('first day of the week', 1), False)
    a.js("window.confirm=()=>true;0"); a.press('Take back'); check('taken back, it is gone everywhere; the other takes its place', [a.until("!document.body.innerText.includes('Fixed in the next version.')"), any(time.sleep(.2) or not any(x['id'] == f['id'] for x in arrived()) for _ in range(15)), [x['lead'] for x in arrived()]], [True, True, ['', '', '']])
    o.js("location.hash='record'"); check('what the owner did is written down', [o.has(t) for t in ('passkey', 'feedback')], [True, True]); o.shot('record'); o.js("location.hash='switches'"); check('what is closed cannot be opened from there', o.has('Not in this version')); o.js("document.querySelector('nav .end').click()"); check('signed out', [o.has('Sign in with a passkey'), http_(ADMIN + '/api/overview')[0]], [True, 401]); o.press('Sign in with a passkey'); check('and in again with the passkey', o.has('unresolved bugs'))
except Exception as e:
    failures += 1; print('FAIL stopped: %r' % e, flush=True); import traceback; traceback.print_exc()
finally:
    for x in (c, c2):
        if x: x.close()
    site.shutdown()
    if srv:
        try: srv.stdin.close(); srv.wait(8)
        except Exception: srv.kill()
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
