#!/usr/bin/env python3
"""Grade report courses under numbers that differ from the course list, in the PACKAGED extension in a real Chrome.
A synthetic school (invented data) in the real markup: the extension finds the courses and their work by itself, reads
the report once, and every course must show its OWN grade. Also the dashboard GPA panel.
Usage: tests/e2e/links.py <extracted-package-folder> <screenshot-folder>"""
import sys, os, time, json, ssl, subprocess, tempfile, threading, http.server
sys.dont_write_bytecode = True   # Chrome will not load a folder holding __pycache__
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from cdp import CDP

EXT, OUT = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True)
PORT = int(os.environ.get('NEXUS_E2E_PORT', 8443)); BASE = 'https://test.schoology.com:%d' % PORT
SITE = {'report': '', 'school': []}; SEEN = []; results = []

def check(name, ok, detail=''):
    results.append(bool(ok)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)

def courses_page():
    return '<ul class="courses-listing mycourses">%s</ul>' % ''.join(
        '<li id="course-%d" class="course-item list-item"><p class="course-info"><span class="course-title">%s</span><span class="course-code gray">X</span></p>'
        '<div class="sections-list"><div class="section-item student-section"><a href="/course/%s"><span class="course-icon"></span>%s</a></div></div></li>'
        % (6100000000 + n, c['name'], c['nav'], c['section']) for n, c in enumerate(SITE['school']))

def materials(course):
    rows = ''.join('<tr class="dr type-assignment odd" id="n-%s"><td class="folder-contents-cell"><div class="s-material-folder-row-wrapper"><div class="item-info">'
                   '<div class="item-title"><a href="/assignment/%s">Task %s</a></div></div></div></td></tr>' % (w, w, w) for w in course['work'])
    return '<div id="main-inner"><table id="folder-contents-table"><tbody>%s</tbody></table></div>' % rows

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split('?')[0]; SEEN.append(path); parts = path.strip('/').split('/')
        head = '<script>window.siteNavigationUiProps={"props":{"user":{"uid":12345,"parentUid":7}}}</script><div id="header"><button>Account</button></div>'
        if path == '/grades/grades': body = SITE['report']
        elif path == '/courses': body = courses_page()
        elif len(parts) == 3 and parts[0] == 'course' and parts[2] == 'materials':
            body = materials(next((c for c in SITE['school'] if c['nav'] == parts[1]), {'work': []}))
        elif path == '/home': body = '<div id="body"><h2>Home</h2></div>'
        else: self.send_response(404); self.end_headers(); return
        self.send_response(200); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.end_headers()
        self.wfile.write(('<!doctype html><title>x | Schoology</title><body>' + head + body).encode())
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
    blank = page('about:blank', 1)
    c.ev(blank, open(os.path.join(HERE, '..', 'fixtures', 'grade-report.js')).read() + ';1')
    SITE['school'] = json.loads(c.ev(blank, 'JSON.stringify(GradeReportFixture.school)'))
    SITE['report'] = c.ev(blank, 'GradeReportFixture.schoolReport()')
    sw = next(t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url'])
    w = c.attach(sw['targetId'])
    everything = lambda: json.loads(c.ev(w, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
    c.ev(w, "chrome.storage.local.set({'nx:settings':{onboarded:true,mode:'redesigned',features:{gradeHistory:true}}}).then(()=>1)")
    home = page(BASE + '/home', 4)
    app = page('chrome-extension://%s/src/app/app.html#grades' % ext, 1)
    scope = 'test.schoology.com:%d|12345' % PORT
    for _ in range(80):
        s = everything()
        data = s.get('nx:data:' + scope) or {}
        if len(data.get('reportLinks', {})) >= 6 and not (s.get('sync') or {}).get('running'): break
        time.sleep(0.5)
    time.sleep(1.5)
    s = everything(); data = s.get('nx:data:' + scope) or {}; links = data.get('reportLinks', {})
    check('the courses were found by the extension itself', len(s.get('courses', [])) == 10, len(s.get('courses', [])))
    want = {x['rid']: x['nav'] for x in SITE['school'] if x['how'] in ('title', 'assessments')}
    check('each differing number is linked to its own course', {k: v['c'] for k, v in links.items()} == want, links)
    check('one course needed its assignments to be identified', [v['m'] for k, v in links.items() if k == '5100000081'] == ['assessments'], links.get('5100000081'))
    expect = {x['nav']: x['expect'] for x in SITE['school']}
    shown = json.loads(c.ev(app, "JSON.stringify([...document.querySelectorAll('.gradeRow')].map(r=>[r.querySelector('b').textContent,(r.querySelector('.right .big')||{}).textContent]))"))
    by_name = [(x['name'], x['expect'] or '—') for x in SITE['school']]
    fits = lambda got, exp: got == exp or got.startswith(exp + ' \u2013 ')      # Schoology's grade, now with a letter beside a bare percentage
    check('every course shows its own grade and no other', sorted(n for n, _ in shown) == sorted(n for n, _ in by_name) and all(any(n == m and fits(g, e) for m, e in by_name) for n, g in shown), shown)
    text = lambda: c.ev(app, 'document.body.innerText')
    check('the look-alike sections stay unresolved, with a reason', 'More than one course here has this name and section' in text(), text()[-600:])
    recorded = sorted({e['c'] for e in data.get('gradeHistory', [])})
    check('history is filed under the course list numbers', recorded == sorted(k for k, v in expect.items() if v), recorded)
    check('the report was asked for once, with no extra request per course or assessment', SEEN.count('/grades/grades') == 1 and not [p for p in SEEN if p.startswith('/assignment')], SEEN)
    c.shot(app, OUT + '/links-grades.png')
    before = len(SEEN)
    c.ev(app, "location.hash='#settings';1"); time.sleep(1)
    c.ev(app, "[...document.querySelectorAll('label')].find(l=>/GPA on the dashboard/.test(l.textContent)).querySelector('input').click();1"); time.sleep(1.5)
    check('turning the panel on reads nothing from Schoology', len(SEEN) == before, SEEN[before:])
    c.ev(app, "location.hash='#grades?'+encodeURIComponent(JSON.stringify({tab:'gpa'}));1"); time.sleep(1)
    gpa = c.ev(app, "document.querySelector('.card .big').textContent")
    c.ev(app, "location.hash='#home';1"); time.sleep(1)
    panel = lambda s: c.ev(s, "(()=>{const el=document.querySelector('.gpapanel')||document.querySelector('#nexus-root,[id^=nexus]')?.shadowRoot?.querySelector('.gpapanel');return el?el.innerText:''})()")
    check('the dashboard panel shows the same GPA', gpa and gpa != '—' and gpa in panel(app), (gpa, panel(app)))
    for width, name in ((1440, 'wide'), (900, 'narrow')):
        c.send('Emulation.setDeviceMetricsOverride', {'width': width, 'height': 900, 'deviceScaleFactor': 1, 'mobile': False}, app); time.sleep(0.8)
        box = json.loads(c.ev(app, "(()=>{const p=document.querySelector('.gpapanel').getBoundingClientRect(),g=document.querySelector('.cgrid').getBoundingClientRect(),t=document.querySelector('.todo').getBoundingClientRect();return JSON.stringify({clear:p.right<=g.left||p.left>=g.right||p.top>=g.bottom||p.bottom<=g.top,todo:p.top>=t.bottom,fits:p.right<=innerWidth})})()"))
        check('at %d wide the panel stands after To do, clear of the course cards' % width, box['clear'] and box['todo'] and box['fits'], box)
        c.shot(app, '%s/dashboard-gpa-%s.png' % (OUT, name))
finally:
    c.close(); srv.shutdown()
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if results.count(False) else 0)
