"""A synthetic Schoology-shaped site for performance tests: made-up courses, nested folders and assignments, with
configurable latency, stalled and failing requests, and a request log. Same page shapes as tests/fixtures/schoology-pages.js.
No real names, ids or addresses."""
import json, time, threading, http.server, ssl, subprocess, tempfile, random, urllib.parse, datetime

def build(courses=3, top=2, depth=2, per_folder=4, hot_per_course=4):
    """courses x (top folders, each `depth` levels deep) x per_folder assignments. Returns the site model."""
    site = {'courses': [], 'folders': {}, 'assignments': {}, 'calendar': {}}
    fid = 1000; aid = 80000000
    now = time.time()
    for c in range(courses):
        cid = str(7100 + c)
        site['courses'].append({'id': cid, 'name': 'Course %d' % (c + 1), 'section': 'SEC%d-A' % c})
        site['folders'][(cid, '')] = {'folders': [], 'items': []}
        site['calendar'][cid] = []
        def make(parent, level):
            nonlocal fid, aid
            node = site['folders'][(cid, parent)]
            for i in range(per_folder):
                aid += 1
                days = random.Random(aid).randint(-40, 60)
                due = now + days * 86400
                a = {'id': str(aid), 'title': 'Task %d' % aid, 'due': due, 'course': cid}
                site['assignments'][a['id']] = a
                node['items'].append(a)
            if level < depth:
                for i in range(top if level == 0 else 2):
                    fid += 1
                    f = str(fid)
                    node['folders'].append((f, 'Folder %s' % f))
                    site['folders'][(cid, f)] = {'folders': [], 'items': []}
                    make(f, level + 1)
        make('', 0)
        allitems = [a for k, v in site['folders'].items() if k[0] == cid for a in v['items']]
        near = sorted(allitems, key=lambda a: abs(a['due'] - now))[:hot_per_course]
        site['calendar'][cid] = [a for a in near if a['due'] > now - 86400]
    return site

def fmt(ts):
    d = datetime.datetime.fromtimestamp(ts)
    return d.strftime('%A, %B ') + str(d.day) + d.strftime(', %Y'), d.strftime('%I:%M %p').lstrip('0').lower()

def row(a):
    day, tm = fmt(a['due'])
    return ('<tr class="dr type-assignment odd" id="n-%s"><td class="folder-contents-cell"><div class="s-material-folder-row-wrapper"><span class="item-icon"><span class="visually-hidden">assignment</span></span>'
            '<div class="item-info"><div class="item-title"><a href="/assignment/%s">%s</a></div><div class="item-subtitle"><span class="small gray">Due %s at %s</span></div></div></div></td></tr>') % (a['id'], a['id'], a['title'], day, tm)
def frow(cid, f, name):
    return '<tr class="material-row-folder dr even" id="f-%s"><td class="folder-contents-cell"><div class="s-material-folder-row-wrapper"><div class="materials-folder item-info"><div class="folder-title"><a href="/course/%s/materials?f=%s">%s</a></div></div></div></td></tr>' % (f, cid, f, name)
def materials(rows): return '<html><body><div id="main-inner"><table id="folder-contents-table"><tbody>%s</tbody></table></div></body></html>' % rows
def assignment(a):
    day, tm = fmt(a['due'])
    return ('<html><body><div id="center-top"><h1 class="page-title">%s</h1></div><div id="main-inner"><div class="assignment-details"><p class="due-date">Due: %s at %s</p></div>'
            '<div class="info-container"><div class="info-text"><div class="info-body"><p>Do the work.</p></div></div><div class="grade-item-header-buttons"><div class="grading-category assignment-param"><span class="param-name">Category:</span> Homework</div></div></div></div></body></html>') % (a['title'], day, tm)
def courses_page(site):
    out = ''
    for c in site['courses']:
        out += ('<li id="course-%d" class="course-item list-item"><p class="course-info"><span class="course-title">%s</span><span class="course-code gray">X1</span></p><div class="sections-list"><div id="section-%s" class="section-item student-section"><a href="/course/%s"><span class="course-icon"></span>%s</a></div></div></li>'
                % (int(c['id']) - 100, c['name'], c['id'], c['id'], c['section']))
    return '<html><body><ul class="courses-listing mycourses">%s</ul></body></html>' % out
def calendar(site, cid):
    h = '<div class="upcoming-events"><div class="upcoming-list">'
    for a in site['calendar'].get(cid, []):
        day, tm = fmt(a['due'])
        h += ('<div class="date-header hidden"><h4>%s</h4></div><div class="upcoming-event course-event hidden" data-start="%d" data-locked=""><div class="upcoming-item-content"><span class="infotip"><a href="/assignment/%s">%s</a><span class="upcoming-time singleday">%s</span></span></div></div>'
              % (day, int(a['due']), a['id'], a['title'], tm))
    return json.dumps({'html': h + '</div></div>'})

class Site:
    def __init__(self, model, latency=0.12, jitter=0.05, stall=(), fail=(), login=False, port=8443):
        self.model = model; self.latency = latency; self.jitter = jitter; self.stall = set(stall); self.fail = set(fail); self.login = login
        self.extra = {}; self.log = []; self.lock = threading.Lock(); self.t0 = time.time(); self.port = port
        site = self
        class H(http.server.BaseHTTPRequestHandler):
            protocol_version = 'HTTP/1.1'
            def do_GET(self):
                p = self.path
                path = p.split('?')[0]
                with site.lock: site.log.append((time.time() - site.t0, p, self.headers.get('Referer')))
                if path == '/home':
                    return self.reply(200, '<div id="header" style="background:#2b5d9b;color:#fff;padding:12px"><a class="profile" href="/user/12345/info">Alex Student</a></div><div id="body" style="padding:20px"><div id="native-feed"><h2>Recent Activity</h2></div></div>', 'text/html', delay=False)
                if path in site.extra: return self.reply(200, site.extra[path], 'text/html', delay=False)
                time.sleep(max(0, site.latency + random.uniform(-site.jitter, site.jitter)))
                if any(s in p for s in site.stall): time.sleep(120); return
                if site.login and path not in ('/home', '/login'): self.send_response(302); self.send_header('Location', '/login'); self.send_header('Content-Length', '0'); self.end_headers(); return
                if path == '/login': return self.reply(200, '<html><body><input type="password"></body></html>', 'text/html', delay=False)
                if any(s in p for s in site.fail): return self.reply(500, 'error', 'text/html', delay=False)
                m = site.model; q = urllib.parse.parse_qs(urllib.parse.urlparse(p).query)
                if path in ('/courses', '/courses/mycourses'): return self.reply(200, courses_page(m), 'text/html', delay=False)
                parts = path.strip('/').split('/')
                if len(parts) == 3 and parts[0] == 'course' and parts[2] == 'materials':
                    node = m['folders'].get((parts[1], (q.get('f') or [''])[0]))
                    if not node: return self.reply(404, 'nf', 'text/html', delay=False)
                    return self.reply(200, materials(''.join(frow(parts[1], f, n) for f, n in node['folders']) + ''.join(row(a) for a in node['items'])), 'text/html', delay=False)
                if len(parts) == 3 and parts[0] == 'course' and parts[2] == 'calendar_ajax': return self.reply(200, calendar(m, parts[1]), 'application/json', delay=False)
                if parts[0] == 'assignment':
                    a = m['assignments'].get(parts[1])
                    if a: return self.reply(200, assignment(a), 'text/html', delay=False)
                return self.reply(404, 'nf', 'text/html', delay=False)
            def reply(self, code, body, ctype, delay=True):
                b = body.encode(); self.send_response(code); self.send_header('Content-Type', ctype + '; charset=utf-8'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
            def log_message(self, *a): pass
        d = tempfile.mkdtemp()
        subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', d + '/k.pem', '-out', d + '/c.pem', '-days', '2', '-subj', '/CN=test.schoology.com'], check=True, capture_output=True)
        class Quiet(http.server.ThreadingHTTPServer):
            daemon_threads = True      # a deliberately stalled request must never keep the test process alive
            def handle_error(self, request, client_address): pass     # a browser closing a connection is normal
        self.srv = Quiet(('127.0.0.1', port), H)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(d + '/c.pem', d + '/k.pem')
        self.srv.socket = ctx.wrap_socket(self.srv.socket, server_side=True)
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()
    def reset(self): self.log = []; self.t0 = time.time()
    def stop(self): self.srv.shutdown(); self.srv.server_close()
    def requests(self, prefix=''):
        return [x for x in self.log if x[1].startswith(prefix) and not x[1].startswith(('/home', '/favicon'))]
