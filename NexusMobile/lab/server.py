"""An invented Schoology for Nexus Mobile's tests: made-up pages from the extension's own fixtures behind a cookie sign-in. This Mac only."""
import json, http.server, urllib.parse, os, sys
D = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'pages.json')))
USERS = {'alice': '4242', 'bob': '5353'}; dead = set(); log = []
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, f, *a): print(f % a, '| from', self.headers.get('Origin') or self.headers.get('Sec-Fetch-Site'), '| signed in' if self.user() else '| no cookie', flush=True) if hasattr(self, 'headers') else None
    def out(self, code, body, headers=()):
        b = body.encode(); self.send_response(code); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.send_header('Content-Length', str(len(b)))
        self.send_header('Content-Security-Policy', "script-src 'self' 'unsafe-inline'; connect-src 'none'")
        for k, v in headers: self.send_header(k, v)
        self.end_headers(); self.wfile.write(b)
    def user(self):
        for c in self.headers.get('Cookie', '').split(';'):
            k, _, v = c.strip().partition('=')
            if k == 'LABSESS' and v in USERS and v not in dead: return v
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); key = u.path + ('?' + u.query if u.query and u.path.endswith('materials') else '')
        if u.path == '/lab/expire': dead.add(u.query); return self.out(200, 'expired')
        if u.path == '/lab/revive': dead.clear(); return self.out(200, 'ok')
        if u.path == '/login': return self.out(200, '<html><head><meta name=viewport content="width=device-width"><style>input,button{display:block;font:17px system-ui;padding:10px;margin:8px 0}</style></head><body><h2>School sign-in (invented)</h2><form method=post action=/login><input name=user aria-label=Username autocapitalize=none><input type=password name=pass aria-label=Password><button>Sign in</button></form></body></html>')
        who = self.user()
        if not who: return self.out(302, '', [('Location', '/login')])
        nav = '<script>window.siteNavigationUiProps = {"props":{"user":{"uid":%s}}};</script>' % USERS[who]
        if u.path in ('/', '/home'): return self.out(200, f'<html><head><title>School kept</title><style>body{{margin:0}}#wrapper{{min-width:980px}}#center-wrapper{{float:left;width:640px}}#right-column{{float:right;width:300px}}</style><meta name="mobile-web-app-capable" content="yes">{nav}</head><body><div id=wrapper><div id=main><div id=main-inner><div id=center-wrapper><h1>Home of {who}</h1><p>As wide as the real one, which says nothing about phones.</p></div></div></div><div id=right-column><h3>Upcoming Events</h3></div></div></body></html>')
        if u.path == '/grades/grades':      # as real ones do: the report numbers the course differently, and knows a score the assignment's page does not show
            return self.out(200, nav + D['grades'].replace('data-id="7100"', 'data-id="99100"').replace('data-parent-id="7100"', 'data-parent-id="99100"').replace('/course/7100"', '/course/99100"').replace('/assignment/8002"', '/assignment/8000003"').replace('World History: Section 1', 'World History: HIST1-S1-A'))
        if u.path.endswith('/info'): u = u._replace(path=u.path[:-5]); key = u.path
        if u.path.startswith('/attachment/'):
            b = b'%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj 3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF'
            self.send_response(200); self.send_header('Content-Type', 'application/pdf'); self.send_header('Content-Disposition', 'attachment; filename="Map handout.pdf"'); self.send_header('Content-Length', str(len(b))); self.end_headers(); return self.wfile.write(b)
        page = D['pages'].get(key)
        if page: page = page.replace('<p>Study the map.</p>', '<p>Study the map.</p><div class="attachments"><a href="/attachment/5501/source/map.pdf">Map handout.pdf</a></div>')
        if page is None: return self.out(404, '')
        if who == 'bob': page = page.replace('World History', 'Art History').replace('Read the chapter', 'Sketch a statue')
        if u.path.startswith('/assignment/') and not self.path.endswith('/info'): return self.out(302, '', [('Location', u.path + '/info')])
        self.out(200, page if page.startswith('"') else nav + page)
    def do_POST(self):
        f = urllib.parse.parse_qs(self.rfile.read(int(self.headers.get('Content-Length', 0))).decode()); who = f.get('user', [''])[0]
        if who in USERS: dead.discard(who); return self.out(302, '', [('Location', '/home'), ('Set-Cookie', f'LABSESS={who}; Path=/; HttpOnly; Max-Age=86400')])
        self.out(302, '', [('Location', '/login')])
http.server.ThreadingHTTPServer(('127.0.0.1', 8765), H).serve_forever()
