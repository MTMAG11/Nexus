"""An invented Schoology for Nexus Mobile's tests: made-up pages from the extension's own fixtures behind a cookie sign-in. This Mac only.
  /lab/reset                      as at the start: every sign-in ends (cookies stay valid only until then), and the settings below go back
  /lab/set?cookie=session         sign-ins last until the app closes, as Schoology's do (or cookie=lasting, the default here)
  /lab/set?sso=off|silent|ask     the school's own form, or another site that knows the person: at once by redirects, or by asking which account
  /lab/set?search=off             the school search does not answer (or search=slow: takes six seconds for more than three letters)
  /lab/set?names=off              pages come without saying whose they are
  /lab/set?down=on                every connection breaks off, as when a phone loses its signal
  /lab/asked                      how often each page was asked for since the start
  /lab/posts                      how many forms have arrived
  /lab/expire?<user>              that person's sign-in ends
"""
import email, html, json, http.server, urllib.parse, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.dont_write_bytecode = True
import course
D = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'pages.json')))
USERS = {'alice': '4242', 'bob': '5353'}; posts = []; asked = {}; live = {}       # every sign-in has its own token, so an old cookie is never taken for a new one
START = {'cookie': 'lasting', 'sso': 'off', 'search': 'on', 'down': 'off', 'home': 'quick', 'names': 'on'}; SET = dict(START)
SCHOOLS = [('1001', 'Alder High School', 'Alder, OR 97000', 'lab.schoology.com'), ('1002', 'Alder Middle School', 'Alder, OR 97000', ''), ('1003', 'Alderwood Academy', 'Alderwood, WA 98000', 'lms.alderwood.edu'), ('1004', 'Birch Elementary', 'Birch, OH 43000', 'birch.schoology.com')]
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8765      # one each for tests that run at the same time
OTHER = f'http://localhost:{PORT}'      # another site as far as cookies go
FORM = '<html><head><meta name=viewport content="width=device-width"><style>input,button,a{display:block;font:17px system-ui;padding:10px;margin:8px 0}</style></head><body><h2>%s</h2>%s</body></html>'
FIELDS = '<form method=post action=%s><input name=user aria-label=Username autocapitalize=none autocomplete=username><input type=password name=pass aria-label=Password autocomplete=current-password><button>Sign in</button></form>'
# As wide and as unaware of phones as the real one: its menus hang from their buttons, the account's from the far right.
MENU = '<div role=menu style="display:none;position:absolute;top:44px;%s;width:260px;background:#fff;color:#222;border:1px solid #999;padding:8px">%s</div>'
def header(who):
    drop = "var m=this.nextElementSibling;m.style.display=m.style.display=='none'?'block':'none'"; b = 'background:none;border:0;color:#fff;font:14px sans-serif;height:44px;padding:0 14px'
    item = lambda n, side, rows: f'<li style="position:relative;list-style:none"><button aria-haspopup=true style="{b}" onclick="{drop}">{n}</button>' + MENU % (side, ''.join(f'<a role=menuitem style="display:block;padding:10px" href="{h}">{t}</a>' for t, h in rows)) + '</li>'
    return ('<div id=header><header role=banner style="background:#0b5a8f;min-width:980px"><nav style="display:flex;height:44px;justify-content:space-between"><ul style="display:flex;margin:0;padding:0">'
        + item('Courses', 'left:0', [('World History', '/course/7100/materials')]) + item('Groups', 'left:0', [('Chess Club', '/home')]) + f'<li style="list-style:none"><button style="{b}">Resources</button></li>' + '</ul><ul style="display:flex;margin:0;padding:0">'
        + ''.join(f'<li style="list-style:none"><a href="{h}" aria-label="{t}" style="{b};display:block;line-height:44px">{t[0]}</a></li>' for t, h in (('Search', '/home'), ('Messages', '/messages'), ('Notifications', '/home/notifications'))) + item(who.title() + ' Invented', 'right:-120px', [('Your Profile', '/home'), ('Settings', '/settings/account'), ('Logout', '/logout')]) + '</ul></nav></header></div>')
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, f, *a): print(f % a, '| from', self.headers.get('Origin') or self.headers.get('Sec-Fetch-Site'), '| signed in' if self.user() else '| no cookie', flush=True) if hasattr(self, 'headers') else None
    def out(self, code, body, headers=()):
        b = body.encode(); self.send_response(code); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.send_header('Content-Length', str(len(b)))
        self.send_header('Content-Security-Policy', "script-src 'self' 'unsafe-inline'; connect-src 'none'")
        for k, v in headers: self.send_header(k, v)
        self.end_headers(); self.wfile.write(b)
    def cookie(self, name):
        for c in self.headers.get('Cookie', '').split(';'):
            k, _, v = c.strip().partition('=')
            if k == name: return v
    def user(self): return live.get(self.cookie('LABSESS'))
    def welcome(self, who): t = os.urandom(6).hex(); live[t] = who; return self.out(302, '', [('Location', '/home'), ('Set-Cookie', f'LABSESS={t}; Path=/; HttpOnly' + ('' if SET['cookie'] == 'session' else '; Max-Age=86400'))])
    # The other site: remembers the person for long, as Google does, and is asked with "which account?" or without a word.
    def other(self, u):
        q = urllib.parse.parse_qs(u.query); who = q.get('as', [self.cookie('IDP') if SET['sso'] == 'silent' else None])[0]; back = f'http://127.0.0.1:{PORT}/login/receive'
        if who in USERS: time.sleep(.7); return self.out(200, f'<html><body onload="setTimeout(() => document.forms[0].submit(), 900)"><p>One moment</p><form method=post action="{back}"><input type=hidden name=user value={who}></form></body></html>')
        known = self.cookie('IDP')
        if known in USERS and SET['sso'] == 'ask': return self.out(200, FORM % ('Choose an account', f'<a href="/idp?as={known}">{known}</a>'))
        return self.out(200, FORM % ('Another site (invented)', FIELDS % '/idp'))
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); key = u.path + ('?' + u.query if u.query and u.path.endswith('materials') else '')
        if u.path == '/lab/expire': [live.pop(t) for t in [t for t, w in live.items() if w == u.query]]; return self.out(200, 'expired')
        if u.path == '/lab/reset': live.clear(); posts.clear(); asked.clear(); SET.update(START); return self.out(200, 'ok')
        if u.path == '/robots.txt': self.send_response(200); self.send_header('Content-Type', 'text/plain'); self.send_header('Content-Length', '13'); self.end_headers(); return self.wfile.write(b'User-agent: *')
        if u.path == '/lab/set': SET.update({k: v[0] for k, v in urllib.parse.parse_qs(u.query).items() if k in START}); return self.out(200, json.dumps(SET))
        if u.path == '/lab/asked': return self.out(200, json.dumps(asked))
        asked[key] = asked.get(key, 0) + 1
        if u.path == '/lab/posts': return self.out(200, str(len(posts)))
        if SET['down'] == 'on': return self.connection.close()
        if u.path == '/lab/school.ics':
            days = [('Teacher Work Day', '20270118', '20270119'), ('Spring Break', '20270322', '20270327'), ('Early Release 12:30pm', '20270210', '20270211'), ('Winter Concert', '20270120', '20270121'), ('Presidents\' Day', '20270215', '20270216')]
            return self.out(200, 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Alder//EN\r\n' + ''.join(f'BEGIN:VEVENT\r\nUID:{a}@alder\r\nSUMMARY:{t}\r\nDTSTART;VALUE=DATE:{a}\r\nDTEND;VALUE=DATE:{z}\r\nEND:VEVENT\r\n' for t, a, z in days) + 'END:VCALENDAR')
        if u.path == '/register/ajax/school':
            q = urllib.parse.parse_qs(u.query).get('jq', [''])[0].lower(); time.sleep(6 if SET['search'] == 'slow' and len(q) > 3 else 0); found = [dict(id=i, title=t, location=p, login_type='schoology', **({'domain': d} if d else {})) for i, t, p, d in SCHOOLS if q in (t + ' ' + p).lower()]
            return self.out(200, json.dumps(found or [{'title': 'No Schools Found'}])) if SET['search'] != 'off' else self.out(302, '', [('Location', '/login')])
        if u.path == '/idp': return self.other(u)
        if u.path == '/login': return self.out(302, '', [('Location', OTHER + '/idp')]) if SET['sso'] != 'off' else self.out(200, FORM % ('School sign-in (invented)', FIELDS % '/login'))
        who = self.user()
        if not who: return self.out(302, '', [('Location', '/login')])
        nav = '<script>window.siteNavigationUiProps = {"props":{"user":{"uid":%s,"name":"%s Invented"}}};</script>' % (USERS[who], who.title()); top = nav + header(who)
        if SET['names'] == 'off': nav = top = ''
        if u.path == '/logout': live.pop(self.cookie('LABSESS'), None); return self.out(302, '', [('Location', '/login')])
        if u.path == '/messages': return self.out(200, f'<html><head><title>Messages | Schoology</title></head><body>{top}<div id=wrapper>{course.letters(who)}</div></body></html>')
        if u.path == '/settings/account': return self.out(200, f'<html><head><title>{u.path.split("/")[-1].title()} | Schoology</title></head><body>{top}<div id=wrapper><div id=main><h1>{u.path.split("/")[-1].title()}</h1></div></div></body></html>')
        if u.path == '/discussion': return self.out(200, f'<html><head><title>Chapter talk | Schoology</title></head><body>{top}<div id=wrapper style="min-width:980px"><div id=main style="width:940px"><h1>Chapter talk</h1><table><tr>' + ''.join(f'<td style="min-width:160px">Column {i}</td>' for i in range(6)) + '</tr></table><form method=post action=/discussion><div style="width:700px"><textarea aria-label=Reply style="width:680px;font-size:11px" name=user></textarea></div><button>Post</button></form><button onclick="document.getElementById(\'pop\').style.display=\'block\'">Submit Assignment</button><div id=pop class=popups-box style="display:none;position:absolute;left:300px;top:200px;width:640px;background:#fff;border:1px solid #999"><h3>Submit</h3><input type=file aria-label=File><textarea style="width:600px" aria-label=Comment></textarea><button>Hand in (invented)</button></div></div></div></body></html>')
        if u.path in ('/', '/home') and SET['home'] == 'slow': time.sleep(3)      # the address is the school's by now, the page still the one before
        if u.path in ('/', '/home'): return self.out(200, f'<html><head><title>School kept</title><style>body{{margin:0}}#wrapper{{min-width:980px}}#center-wrapper{{float:left;width:640px}}#right-column{{float:right;width:300px}}</style><meta name="mobile-web-app-capable" content="yes">{nav}</head><body>{header(who)}<div id=wrapper><div id=main><div id=main-inner><div id=center-wrapper><h1>Home of {who}</h1><p>As wide as the real one, which says nothing about phones.</p></div></div></div><div id=right-column><h3>Upcoming Events</h3></div></div></body></html>')
        if u.path == '/grades/grades':      # as real ones do: the report numbers the course differently, and knows a score the assignment's page does not show
            return self.out(200, nav + D['grades'].replace('data-id="7100"', 'data-id="99100"').replace('data-parent-id="7100"', 'data-parent-id="99100"').replace('/course/7100"', '/course/99100"').replace('/assignment/8002"', '/assignment/8000003"').replace('World History: Section 1', 'World History: HIST1-S1-A'))
        if u.path.endswith('/info'): u = u._replace(path=u.path[:-5]); key = u.path
        if u.path.startswith('/attachment/'):
            slow = '/5502/' in u.path; name = 'Rubric' if slow else 'Map handout'; time.sleep(4 if slow else 0)
            b = b'%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj 3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF'
            self.send_response(200); self.send_header('Content-Type', 'application/pdf'); self.send_header('Content-Disposition', f'attachment; filename="{name}.pdf"'); self.send_header('Content-Length', str(len(b))); self.end_headers(); return self.wfile.write(b)
        q = urllib.parse.parse_qs(u.query); page = course.answer(u.path, q, D) or D['pages'].get(key)
        if page and u.path == '/course/7100/materials': page = course.materials(page, q.get('f', [None])[0])
        if page and u.path == '/assignment/8000002': page = course.assigned(page)
        # As at a real school: a course's own menu stands before the page in the document, and beside it on a wide screen.
        if page and u.path.startswith('/assignment/'): page = page.replace('<div id="main-inner">', '<div id="container"><div id="sidebar-left" style="float:left;width:220px">' + ''.join(f'<p><a href="/home">Course menu {i}</a></p>' for i in range(14)) + '</div><div id="main-inner">')
        # A reading aid that the school's page pins to the right of the title, over its end where there is no room (seen on the real phone, 2026-12-28).
        if page and u.path.startswith('/assignment/'): page = page.replace('<div id="center-top">', '<div id="center-top" style="position:relative"><div style="position:absolute;left:60px;top:4px;width:96px;height:32px"><button>Reading aid</button></div>', 1)
        if page: page = page.replace('<p>Study the map.</p>', '<p>Study the map.</p><div class="attachments"><a href="/attachment/5501/source/map.pdf">Map handout.pdf</a> <a href="/attachment/5502/source/rubric.pdf">Rubric.pdf</a></div>')
        if page is None: return self.out(404, '')
        if who == 'bob': page = page.replace('World History', 'Art History').replace('Read the chapter', 'Sketch a statue')
        if u.path.startswith('/assignment/') and not self.path.endswith('/info'): return self.out(302, '', [('Location', u.path + '/info')])
        self.out(200, page if page.startswith(('"', '{')) else top + page)
    def do_POST(self):
        if SET['down'] == 'on': return self.connection.close()
        posts.append(self.path)
        if self.path == '/lab/handin':      # what a student hands in, as it arrived: the words, and a file's name and size
            m = email.message_from_bytes(b'Content-Type: ' + self.headers.get('Content-Type', '').encode() + b'\r\n\r\n' + self.rfile.read(int(self.headers.get('Content-Length', 0)))); got = {}
            for q in m.get_payload() if m.is_multipart() else []: n = q.get_param('name', header='content-disposition'); b = q.get_payload(decode=True) or b''; got[n] = f'{len(b)} bytes' if q.get_filename() and b else b.decode(errors='replace').strip()
            words = html.escape(got.get('words', '')); return self.out(200, f'<html><head><title>Handed in</title></head><body><h1>Handed in</h1><p>Words: {words}</p><p>File: {got.get("file") or "none"}</p></body></html>')
        f = urllib.parse.parse_qs(self.rfile.read(int(self.headers.get('Content-Length', 0))).decode()); who = f.get('user', [''])[0]
        if self.path == '/discussion': return self.out(302, '', [('Location', '/discussion')])
        if self.path == '/idp' and who in USERS: return self.out(302, '', [('Location', '/idp?as=' + who), ('Set-Cookie', f'IDP={who}; Path=/; HttpOnly; Max-Age=8640000')])
        if who in USERS: return self.welcome(who)
        self.out(302, '', [('Location', '/login')])
http.server.ThreadingHTTPServer(('127.0.0.1', PORT), H).serve_forever()
