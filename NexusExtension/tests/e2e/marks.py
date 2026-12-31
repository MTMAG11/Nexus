#!/usr/bin/env python3
"""Prioritized work, hidden grades and the note about Schoology Plus, clicked in a real Chrome: each is kept over a reload, reaches the other
open tab, and hiding a grade changes nothing that was read. Invented school.
Usage: tests/e2e/marks.py [extension folder] [folder for pictures]"""
import json, os, shutil, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, '..', 'perf')]
import synth
from cdp import CDP
SRC = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else '.'); OUT = sys.argv[2] if len(sys.argv) > 2 else ''; PORT = int(os.environ.get('NEXUS_E2E_PORT', '8443')); BASE = 'https://test.schoology.com:%d' % PORT
pkg = os.path.join(tempfile.mkdtemp(), 'x'); shutil.copytree(SRC, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
site = synth.build(courses=2, top=1, depth=1, per_folder=1); srv = synth.Site(site, latency=0, jitter=0, port=PORT)
PAGE = '<html><body><div id="header"><a class="profile" href="/user/12345/info">Alex Student</a></div><div id="body"><p>%s</p></div>%s</body></html>'
srv.extra = {'/calendar': PAGE % ('Calendar', ''), '/user/12345/info': PAGE % ('Profile', "<script>setTimeout(()=>{const e=document.createElement('div');e.id='splus-settings';document.body.append(e)},900)</script>")}
checks = failures = 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
c = CDP(tempfile.mkdtemp()); c.vouch = True
try:
    ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; sw = c.worker(ext); now = int(time.time() * 1000)
    SCOPE = 'test.schoology.com:%d|12345' % PORT
    names = {'11': ('Lab report', 1), '12': ('Essay draft', 2), '13': ('Problem set', 3)}
    items = {i: {'schoologyId': i, 'title': t, 'courseId': '101', 'courseName': 'Biology', 'due': time.strftime('%Y-%m-%dT12:00', time.localtime(time.time() + d * 86400)), 'url': BASE + '/assignment/' + i, 'kind': 'assignment', 'seenAt': now, 'fetchedAt': now} for i, (t, d) in names.items()}
    grades = {'fetchedAt': now, 'courses': [{'id': '101', 'title': 'Biology', 'grade': {'percent': 91.37, 'percentShown': '91.37%', 'letter': ''}, 'periods': []}, {'id': '102', 'title': 'English', 'grade': {'percent': 84.25, 'percentShown': '84.25%', 'letter': ''}, 'periods': []}]}
    get = lambda k: json.loads(c.ev(sw, "chrome.storage.local.get(%s).then((r)=>JSON.stringify(r[%s]??null))" % (json.dumps(k), json.dumps(k))))
    c.ev(sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps({'items': items, 'courses': [{'id': '101', 'name': 'Biology', 'listed': True}, {'id': '102', 'name': 'English', 'listed': True}], 'origin': BASE, 'nx:scope': SCOPE, 'nx:grades:' + SCOPE: grades,
        'lastSync': {'at': now, 'status': 'done', 'mode': 'quick', 'new': 0, 'changed': 0, 'unchanged': 0}, 'autoAt': now, 'nx:gradesState': {'scope': SCOPE, 'at': now, 'running': False, 'ok': True, 'why': ''},
        'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': 'nexus-light'}}))
    def page(url, w=1280):
        s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s)
        c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': 900, 'deviceScaleFactor': 1, 'mobile': False}, s); c.send('Page.navigate', {'url': url}, session=s); return s
    DEEP = "const deep=(r,q)=>{const o=[...r.querySelectorAll(q)];for(const e of r.querySelectorAll('*'))if(e.shadowRoot)o.push(...deep(e.shadowRoot,q));return o};const all=(q)=>deep(document,q),press=(re)=>{const b=all('button').find((x)=>re.test(x.getAttribute('aria-label')||x.title||x.textContent));if(b)b.click();return !!b};"
    js = lambda s, body: c.ev(s, '(()=>{%s%s})()' % (DEEP, body))
    def until(s, body, limit=8):
        end = time.time() + limit
        while time.time() < end:
            try:
                if js(s, body): return True
            except RuntimeError: pass
            time.sleep(.05)
        return False
    app = 'chrome-extension://%s/src/app/app.html' % ext
    s = page(app); two = page(app)
    check('Home lists the work', until(s, "return all('button.star').length>=3"))
    check('nothing is prioritized yet', js(s, "return all('.grp.gold').length"), 0)
    star = lambda s, title: js(s, "const r=all('button.star').find((b)=>(b.getAttribute('aria-label')||'').includes(%s));r&&r.click();return !!r" % json.dumps(title))
    check('the star is pressed', star(s, 'Essay draft'))
    check('the section appears', until(s, "return all('.grp.gold').length===1"))
    check('and in the other open tab', until(two, "return all('.grp.gold').length===1"))
    check('the star is stored, by assignment', list((get('nx:data:' + SCOPE) or {}).get('starred', {})), ['12'])
    ROWS = "return all('button.star').map((b)=>(b.getAttribute('aria-label')||'').replace(/^[^:]*: ?/,''))"
    rows = js(s, ROWS); check('it leads the list and is there once', [('Essay draft' in rows[0]), sum('Essay draft' in r for r in rows)], [True, 1])
    if OUT: time.sleep(.4); c.shot(s, os.path.join(OUT, 'marks-prioritized.png'))
    js(s, 'window.__before=1'); c.send('Page.reload', session=s); check('it is kept over a reload', until(s, "return !window.__before&&all('.grp.gold').length===1"))      # not the page of before, which answers for a moment longer
    tick = "const r=all('button.star').find((b)=>(b.getAttribute('aria-label')||'').includes('Essay draft'));let e=r;while(e&&!e.querySelector('button.tick,.tick,input[type=checkbox],[role=checkbox]'))e=e.parentElement;const t=e.querySelector('button.tick,.tick,input[type=checkbox],[role=checkbox]');t.click();return true"
    js(s, tick); check('done work leaves the section', until(s, "return all('.grp.gold').length===0"))
    check('and keeps its star, for an undo', [list(get('nx:data:' + SCOPE)['starred']), list(get('nx:data:' + SCOPE)['completed'])], [['12'], ['12']])
    js(s, "press(/^Undo/)"); check('Undo brings it back prioritized', until(s, "return all('.grp.gold').length===1"))
    star(s, 'Essay draft'); check('pressed again, it is an ordinary row', until(s, "return all('.grp.gold').length===0&&all('button.star').length>=3"))
    # grades hidden
    TEXT = "return /91\\.|84\\.2/.test(all('main,.panel,.card,.ccard,nav').map((e)=>e.innerText).join(' '))"
    check('grades are on Home', until(s, TEXT))
    before = [get('nx:grades:' + SCOPE), get('nx:hist:' + SCOPE)]
    check('the eye is pressed', js(s, "return press(/^Hide grades/)"))
    check('no grade is left on Home', until(s, TEXT.replace('return ', 'return !'))); check('nor in the other tab', until(two, TEXT.replace('return ', 'return !')))
    for v in ('grades', 'courses', 'assignments'):
        js(s, "location.hash='#%s';return 1" % v); time.sleep(.5); check('nor under ' + v, js(s, TEXT), False)
    if OUT: js(s, "location.hash='#home';return 1"); time.sleep(.6); c.shot(s, os.path.join(OUT, 'marks-hidden.png'))
    c.send('Page.reload', session=s); time.sleep(1.2); check('hidden stays hidden over a reload', js(s, TEXT), False)
    check('what was read is untouched', [get('nx:grades:' + SCOPE), get('nx:hist:' + SCOPE)] == before)
    js(s, "location.hash='#home';return 1"); until(s, "return press(/^Show grades/)"); check('the eye shows them again', until(s, TEXT))
    # Schoology Plus
    s = page(BASE + '/calendar'); until(s, "return !!document.querySelector('#nexus-ext-rail,#nexus-ext-launcher')"); time.sleep(2)
    check('no note where no other extension changes the page', js(s, "return !!document.getElementById('nexus-ext-clash')"), False)
    s = page(BASE + '/user/12345/info'); check('Schoology Plus, starting later, is noticed', until(s, "return (document.getElementById('nexus-ext-clash')?.shadowRoot.textContent||'').includes('Schoology Plus')"))
    if OUT: c.shot(s, os.path.join(OUT, 'marks-clash.png'))
    js(s, "document.getElementById('nexus-ext-clash').shadowRoot.querySelector('button').click();return 1"); check('OK puts the note away', until(s, "return !document.getElementById('nexus-ext-clash')"))
    s = page(BASE + '/user/12345/info'); until(s, "return !!document.querySelector('#nexus-ext-rail,#nexus-ext-launcher')"); time.sleep(2.5); check('for good', js(s, "return !!document.getElementById('nexus-ext-clash')"), False)
    check('nothing new is asked of Chrome', json.load(open(os.path.join(pkg, 'manifest.json'))).get('permissions'), ['storage', 'offscreen', 'alarms', 'scripting'])
finally: c.close(); srv.stop()
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
