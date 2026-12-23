#!/usr/bin/env python3
"""A long school history in the PACKAGED extension, in a real Chrome against a synthetic site (invented data): 200 past
pieces of work, mostly finished, must not be shown as past due. Also the navigation layouts, with screenshots.
Usage: tests/e2e/history.py <extracted-package-folder> <screenshot-folder>"""
import sys, os, time, json, ssl, subprocess, tempfile, threading, datetime, http.server
sys.dont_write_bytecode = True   # Chrome will not load a folder holding __pycache__
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from cdp import CDP

EXT, OUT = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True)
PORT = int(os.environ.get('NEXUS_E2E_PORT', 8443)); BASE = 'https://test.schoology.com:%d' % PORT
SITE = {'report': ''}; results = []
HEAD = '<script>window.siteNavigationUiProps={"props":{"user":{"uid":12345,"parentUid":7}}}</script><div id="header"><button>Account</button></div>'

def check(name, ok, detail=''):
    results.append(bool(ok)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split('?')[0]
        if path == '/grades/grades': body = HEAD + SITE['report']
        elif path == '/home': body = HEAD + '<div id="body"><h2>Home</h2></div>'
        else: self.send_response(404); self.end_headers(); return
        self.send_response(200); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.end_headers()
        self.wfile.write(('<!doctype html><title>x | Schoology</title><body>' + body).encode())
    def log_message(self, *a): pass

# (how many, the grade cell the report shows or None for no report row, extra saved fields, expected state)
NOW = datetime.datetime.now()
day = lambda n: (NOW + datetime.timedelta(days=n)).strftime('%Y-%m-%dT12:00')
ms = int(NOW.timestamp() * 1000)
points = '<span class="awarded-grade"><span class="rounded-grade">%d</span></span><span class="max-grade"> / 10</span>'
dash = '<span class="no-grade">&mdash;</span>'
exception = lambda k, t: '<span class="exception-grade-wrapper"><span class="exception-icon %s"></span><span class="exception-text">%s</span></span>' % (k, t)
GROUPS = [
    (140, points % 9, {}, 'finished'), (10, points % 0, {}, 'finished'),
    (10, dash + '<span class="grade-pending-icon"><span class="visually-hidden">This student has made a submission that has not been graded.</span></span>', {}, 'finished'),
    (8, exception('excused', 'Exempt'), {}, 'finished'), (6, exception('missing', 'Missing'), {}, 'missing'),
    (6, None, {'submission': 'submitted', 'submissionAt': ms}, 'finished'),
    (4, dash, {'submission': 'missing', 'submissionAt': ms}, 'overdue'), (3, None, {}, 'done'), (13, dash, {}, 'unverified'),
]
items, rows, done, n = {}, [], {}, 9000000
for count, cell, extra, state in GROUPS:
    for _ in range(count):
        n += 1; k = str(n)
        items[k] = dict({'schoologyId': k, 'kind': 'assignment', 'courseId': '7100' if n % 2 else '7200', 'courseName': 'World History' if n % 2 else 'Biology',
                         'title': 'Task %d' % (n % 100), 'url': BASE + '/assignment/' + k, 'due': day(-3 - n % 90), 'seenAt': ms}, **extra)
        if state == 'done': done[k] = ms
        if cell is not None: rows.append((items[k]['courseId'], k, cell))
for i in range(5):
    n += 1; k = str(n)
    items[k] = {'schoologyId': k, 'kind': 'assignment', 'courseId': '7100', 'courseName': 'World History', 'title': 'Coming %d' % i, 'url': BASE + '/assignment/' + k, 'due': day(2 + i), 'seenAt': ms}

def report():
    cell = lambda cls, h: '<td class="%s">%s</td>' % (cls, h)
    row = lambda kind, i, parent, title, grade: '<tr class="report-row %s-row" data-id="%s" data-parent-id="%s">%s%s</tr>' % (kind, i, parent, cell('title-column', title), cell('grade-column', grade))
    out = ''
    for cid, name in (('7100', 'World History'), ('7200', 'Biology')):
        body = row('course', cid, '', 'Course Grade', dash) + row('period', '900', cid, '<span class="title">S1</span>', dash) + row('category', '900-1', '900', '<span class="title">Work</span>', dash)
        body += ''.join(row('item', k, '900-1', '<a href="/assignment/%s">Task</a>' % k, g) for c, k, g in rows if c == cid)
        out += '<div class="gradebook-course"><div class="gradebook-course-title"><a href="/course/%s">%s</a></div><table><tbody>%s</tbody></table></div>' % (cid, name, body)
    return '<div id="main"><div class="gradebook-container">%s</div></div>' % out
SITE['report'] = report()

d = tempfile.mkdtemp()
subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', d + '/k.pem', '-out', d + '/c.pem', '-days', '2', '-subj', '/CN=test.schoology.com'], check=True, capture_output=True)
srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORT), H); ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(d + '/c.pem', d + '/k.pem')
srv.socket = ctx.wrap_socket(srv.socket, server_side=True); threading.Thread(target=srv.serve_forever, daemon=True).start()

c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']; time.sleep(1.5)
    def page(url, wait=3):
        s = c.attach(c.send('Target.createTarget', {'url': url})['targetId']); c.send('Page.enable', session=s)
        c.send('Emulation.setDeviceMetricsOverride', {'width': 1360, 'height': 850, 'deviceScaleFactor': 1, 'mobile': False}, session=s); time.sleep(wait); return s
    sw = next(t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url'])
    w = c.attach(sw['targetId'])
    state = {'nx:settings': {'onboarded': True, 'mode': 'redesigned'}, 'items': items, 'lastSync': {'at': ms, 'mode': 'quick', 'status': 'done'}, 'origin': BASE,
             'courses': [{'id': '7100', 'name': 'World History', 'listed': True}, {'id': '7200', 'name': 'Biology', 'listed': True}]}
    c.ev(w, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(state))
    home = page(BASE + '/home', 6)
    everything = lambda: json.loads(c.ev(w, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
    scope = 'test.schoology.com:%d|12345' % PORT
    data = everything().get('nx:data:' + scope) or {}; data['completed'] = done
    data.setdefault('v', 1); c.ev(w, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps({'nx:data:' + scope: data}))
    app = page('chrome-extension://%s/src/app/app.html#grades' % ext, 1)
    for _ in range(30):
        if everything().get('nx:grades:' + scope): break
        time.sleep(0.5)
    go = lambda view, wait=1.5: (c.ev(app, "location.hash=%s;1" % json.dumps(view)), time.sleep(wait))
    text = lambda: c.ev(app, 'document.body.innerText')
    check('nothing saved was lost on the way', len(everything().get('items', {})) == len(items), len(everything().get('items', {})))
    go('home'); home_text = text()
    check('only confirmed work is called missing or overdue', 'MISSING OR OVERDUE (10)' in home_text.upper(), home_text[:900])
    check('old unconfirmed work is set apart, not called overdue', '13 past items with status to check' in home_text, home_text[:900])
    c.shot(app, OUT + '/dashboard-full.png')
    counts = {}
    for view in ('overdue', 'review'):
        go('assignments?' + json.dumps({'view': view}).replace('{', '%7B').replace('}', '%7D').replace('"', '%22').replace(' ', ''))
        counts[view] = c.ev(app, "document.querySelectorAll('#nx-main .list > li, #nx-main tbody tr').length")
    check('the Assignments screen agrees', counts == {'overdue': 10, 'review': 13}, counts)
    c.shot(app, OUT + '/assignments-review.png')
    setting = lambda patch: (c.ev(app, "chrome.runtime.sendMessage({type:'nxSettings',patch:%s}).then(()=>1)" % json.dumps(patch)), time.sleep(1.2))
    go('home')
    for layout in ('compact', 'hidden'):
        setting({'nav': {'layout': layout}})
        width = c.ev(app, "(document.querySelector('nav.side')||{}).offsetWidth||0")
        check('%s navigation takes less room' % layout, width == (56 if layout == 'compact' else 0), width)
        c.shot(app, OUT + '/dashboard-%s.png' % layout)
        rail = c.ev(home, "(()=>{const h=document.getElementById('nexus-ext-rail');return h?[h.getBoundingClientRect().width,getComputedStyle(document.body).marginLeft]:null})()")
        check('%s rail on the Schoology page' % layout, rail and (rail == [52, '52px'] if layout == 'compact' else rail[0] < 160 and rail[1] != '84px'), rail)
        c.shot(home, OUT + '/schoology-%s.png' % layout)
    setting({'nav': {'layout': 'full'}}); setting({'themeId': 'midnight'})
    c.shot(app, OUT + '/dashboard-midnight.png'); c.shot(home, OUT + '/schoology-full-midnight.png')
finally:
    c.close(); srv.shutdown()
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if results.count(False) else 0)
