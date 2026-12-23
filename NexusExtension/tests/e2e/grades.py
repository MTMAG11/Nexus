#!/usr/bin/env python3
"""Official grades in the PACKAGED extension, in a real Chrome against a synthetic site (invented data, local HTTPS):
the report is read once, shown, kept per account, hidden after sign-out, and a redirect to another site never leaves.
Usage: tests/e2e/grades.py <extracted-package-folder> <screenshot-folder>"""
import sys, os, time, json, ssl, subprocess, tempfile, threading, http.server
sys.dont_write_bytecode = True   # Chrome will not load a folder holding __pycache__
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from cdp import CDP

EXT, OUT = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True)
PORT = int(os.environ.get('NEXUS_E2E_PORT', 8443)); BASE = 'https://test.schoology.com:%d' % PORT
STATE = {'mode': 'ok', 'uid': '12345', 'report': ''}; SEEN = []; results = []

def check(name, ok, detail=''):
    results.append(bool(ok)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split('?')[0]; host = self.headers.get('Host', '').split(':')[0]; SEEN.append((host, path))
        head = ('<script>window.siteNavigationUiProps={"props":{"user":{"uid":%s,"parentUid":7}}}</script><div id="header"><button>Account</button></div>'
                '<div id="center"><a href="/user/555/info">A classmate</a></div>') % STATE['uid']
        if path == '/grades/grades' and STATE['mode'] == 'redirect':
            self.send_response(302); self.send_header('Location', 'https://images.cdn-nexus-test.com:%d/elsewhere' % PORT); self.end_headers(); return
        if path == '/grades/grades':
            body = '<form><input type="password"></form>' if STATE['mode'] == 'login' else head + STATE['report']
        elif path == '/login':
            body = '<form id="body"><input type="password"></form>'     # nobody is signed in here
        else:
            body = head + '<div id="body"><h2>Home</h2></div>'
        self.send_response(200); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.end_headers()
        self.wfile.write(('<!doctype html><title>x | Schoology</title><body>' + body).encode())
    def log_message(self, *a): pass

d = tempfile.mkdtemp()
subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', d + '/k.pem', '-out', d + '/c.pem', '-days', '2', '-subj', '/CN=test.schoology.com'], check=True, capture_output=True)
srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORT), H); ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(d + '/c.pem', d + '/k.pem')
srv.socket = ctx.wrap_socket(srv.socket, server_side=True); threading.Thread(target=srv.serve_forever, daemon=True).start()

c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']; time.sleep(1.5)
    def page(url, wait=3):
        s = c.attach(c.send('Target.createTarget', {'url': url})['targetId']); c.send('Page.enable', session=s); time.sleep(wait); return s
    # the invented report, made by the same fixture the unit tests use
    blank = page('about:blank', 1)
    c.ev(blank, open(os.path.join(HERE, '..', 'fixtures', 'grade-report.js')).read() + ';1')
    STATE['report'] = c.ev(blank, "GradeReportFixture.page().replace('<div id=\"header\"></div>','')")
    sw = next(t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url'])
    w = c.attach(sw['targetId'])
    def store(key): return json.loads(c.ev(w, "chrome.storage.local.get(null).then(r=>JSON.stringify(r[%s]===undefined?null:r[%s]))" % (json.dumps(key), json.dumps(key))))
    c.ev(w, "chrome.storage.local.set({'nx:settings':{onboarded:true,mode:'redesigned',features:{gradeHistory:true}},courses:[{id:'7100',name:'World History',listed:true},{id:'7200',name:'English 10',listed:true}]}).then(()=>1)")
    scope = 'test.schoology.com:%d|12345' % PORT
    page(BASE + '/home', 6)
    scope = store('nx:scope') or scope
    check('the account is confirmed from the page header', scope.endswith('|12345'), scope)
    app = page('chrome-extension://%s/src/app/app.html#grades' % ext, 1)
    for _ in range(20):
        if store('nx:grades:' + scope): break
        time.sleep(0.5)
    time.sleep(1.5)
    text = lambda: c.ev(app, 'document.body.innerText')
    saved = store('nx:grades:' + scope)
    check('the report is fetched and saved for this account', saved and len(saved['courses']) == 3, saved and len(saved['courses']))
    check('official grades are shown, a letter-only one as a letter', '95.39%' in text() and 'B+' in text() and 'Updated' in text() and 'Schoology’s grade report' in text() and 'Official (from Schoology)' not in text(), text()[:300])
    check('one request for the report, and none per course or assessment', [p for _, p in SEEN].count('/grades/grades') == 1, [p for _, p in SEEN])
    check('no comment text is stored', 'private comment' not in c.ev(w, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
    check('history holds what Schoology said', any(e['src'] == 'schoology' for e in store('nx:data:' + scope)['gradeHistory']))
    c.shot(app, OUT + '/grades-overview.png')
    c.ev(app, "(()=>{[...document.querySelectorAll('button,[role=tab]')].find(e=>e.textContent.trim()==='Insights').click();return 1})()"); time.sleep(1.5)
    c.ev(app, "(()=>{const s=document.querySelector('select[aria-label=\"Insights course\"]');s.value='7100';s.dispatchEvent(new Event('change',{bubbles:true}));return 1})()"); time.sleep(1.5)
    check('insights name the categories and say how the calculation compares', 'Quizzes' in text() and 'Worked out from your scores' in text(), text()[:600])
    c.shot(app, OUT + '/grades-insights.png')
    c.ev(app, "(()=>{[...document.querySelectorAll('button,[role=tab]')].find(e=>e.textContent.trim()==='Overview').click();return 1})()"); time.sleep(1)
    def refresh():
        time.sleep(16); c.ev(app, "chrome.runtime.sendMessage({type:'nxGrades',force:true}).then(r=>JSON.stringify(r))"); time.sleep(3)
    # the next reading shows a different grade: the change is noted, and earlier history stays as it was
    first = STATE['report']; before = store('nx:data:' + scope)['gradeHistory']
    STATE['report'] = first.replace('95.39%', '93.10%').replace('84.62%', '79.49%'); refresh()
    data = store('nx:data:' + scope)
    check('a changed grade is added to history after the old observations', data['gradeHistory'][:len(before)] == before and len(data['gradeHistory']) > len(before), data['gradeHistory'])
    check('the changed category grade is listed as a change', any(e['t'] == 'category' and '79.49' in e['to'] for e in data.get('gradeChanges', [])), data.get('gradeChanges'))
    saved = store('nx:grades:' + scope)
    STATE['mode'] = 'redirect'; del SEEN[:]; refresh()
    check('a redirect to another site is not followed there', not [x for x in SEEN if x[0] != 'test.schoology.com'] and ('test.schoology.com', '/grades/grades') in SEEN, SEEN)
    check('and the last good report stays', store('nx:grades:' + scope) == saved, store('nx:gradesState'))
    STATE['mode'] = 'login'; refresh()
    check('a sign-in page is not read as "no grades"', store('nx:grades:' + scope) == saved and not store('nx:gradesState')['ok'], store('nx:gradesState'))
    STATE['mode'] = 'ok'; page(BASE + '/login', 3)
    check('a sign-in page locks the account, keeping what was saved', store('nx:locked') is True and store('nx:grades:' + scope) == saved)
    check('nothing academic is shown while locked', '95.39%' not in text() and 'World History' not in text(), text()[:200])
    STATE['uid'] = '999'; page(BASE + '/home?other', 6)
    time.sleep(1)
    check('another account never sees the first one\'s grades', (store('nx:scope') or '').endswith('|999') and store('nx:locked') is None, store('nx:scope'))
    check('the first account\'s saved report is untouched', store('nx:grades:' + scope) == saved)
finally:
    c.close(); srv.shutdown()
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if results.count(False) else 0)
