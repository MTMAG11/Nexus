#!/usr/bin/env python3
"""An ordinary Schoology page carries only what it shows; the workspace's screens come when something needs them, and every way to them works.
Also: a tab nobody looks at waits with redrawing, and catches up when it is looked at. Invented school, a real Chrome.
Usage: tests/e2e/parts.py [extension folder] [folder for pictures]"""
import json, os, shutil, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, '..', 'perf')]
import synth
from cdp import CDP
SRC = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else '.'); OUT = sys.argv[2] if len(sys.argv) > 2 else ''; PORT = int(os.environ.get('NEXUS_E2E_PORT', '8443')); BASE = 'https://test.schoology.com:%d' % PORT
pkg = os.path.join(tempfile.mkdtemp(), 'x'); shutil.copytree(SRC, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
site = synth.build(courses=3, top=1, depth=1, per_folder=4); srv = synth.Site(site, latency=0, jitter=0, port=PORT); cid = site['courses'][0]['id']; aid = next(iter(site['assignments']))
PAGE = '<html><body><div id="header"><a class="profile" href="/user/12345/info">Alex Student</a></div><div id="body"><p>%s</p></div></body></html>'
srv.extra = {'/calendar': PAGE % 'Calendar', '/grades/grades': PAGE % 'Grades', '/course/%s/updates' % cid: PAGE % 'Updates', '/user/12345/info': PAGE % 'Profile'}
checks = failures = 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; sw = c.worker(ext); now = int(time.time() * 1000)
    items = {a['id']: {'schoologyId': a['id'], 'title': a['title'], 'courseId': a['course'], 'courseName': 'Course', 'due': time.strftime('%Y-%m-%dT%H:%M', time.localtime(a['due'])), 'url': BASE + '/assignment/' + a['id'], 'kind': 'assignment', 'seenAt': now, 'fetchedAt': now} for a in site['assignments'].values()}
    seed = {'items': items, 'courses': [{'id': x['id'], 'name': x['name'], 'section': x['section']} for x in site['courses']], 'origin': BASE, 'nx:scope': 'test.schoology.com:%d|12345' % PORT, 'lastSync': {'at': now, 'status': 'done', 'mode': 'quick', 'new': 0, 'changed': 0, 'unchanged': 0}, 'autoAt': now}
    put = lambda v: c.ev(sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(v))
    look = lambda **k: put({'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': 'midnight', **k}})
    put(seed); look()
    def open_(path, wait='#nexus-ext-rail,#nexus-ext-launcher'):
        s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s); c.events.clear(); c.send('Runtime.enable', session=s); c.send('Page.navigate', {'url': BASE + path}, session=s)
        until(s, "!!document.querySelector('%s')" % wait); return s
    def until(s, js, limit=8):
        end = time.time() + limit
        while time.time() < end:
            try:
                if c.ev(s, js): return True
            except RuntimeError: pass
            time.sleep(.05)
        return False
    def holds(s):      # what the extension's own side of this page has loaded
        c.ev(s, '1'); ids = [e['params']['context']['id'] for e in c.events if e.get('method') == 'Runtime.executionContextCreated' and e.get('sessionId') == s and ext in e['params']['context']['origin']]
        r = c.send('Runtime.evaluate', {'expression': '[typeof NexusApp,typeof NexusViewsSettings,typeof NexusWhatIfPage,typeof NexusKit].map((x)=>x==="object")', 'contextId': ids[-1], 'returnByValue': True}, s); return r['result'].get('value')
    IN = "const L=document.getElementById('nexus-ext-launcher')?.shadowRoot,R=document.getElementById('nexus-ext-rail')?.shadowRoot,by=(r,t)=>[...r.querySelectorAll('button')].find((b)=>b.textContent.includes(t));"
    s = open_('/calendar'); check('an ordinary page has no screens and no what-if panel', holds(s), [False, False, False, True])
    check('its side bar is drawn, with no second button', c.ev(s, "(()=>{%sreturn [!L,!!by(R,'This page'),!!by(R,'Customize')]})()" % IN), [True, True, True])
    STU = "document.getElementById('nexus-ext-workspace')?.shadowRoot"
    c.ev(s, "scrollTo(0,40)"); c.ev(s, "(()=>{%sby(R,'Customize').click()})()" % IN); check('Customize goes straight to Studio, with every theme and the page beside it', until(s, "(()=>{const r=%s;return !!r&&r.querySelectorAll('.mk.full .mkpick').length>=20&&!!r.querySelector('.stg .ccard')})()" % STU))
    if OUT: time.sleep(.6); c.shot(s, os.path.join(OUT, 'parts-studio.png'))
    c.ev(s, "[...%s.querySelectorAll('.mk button')].find(b=>b.textContent==='Cancel').click()" % STU); check('and leaving Studio goes back to the page it was opened from', until(s, "location.pathname==='/calendar'&&!!document.getElementById('nexus-ext-rail')?.shadowRoot"))
    s = open_('/course/%s/updates' % cid, '#nexus-ext-chrome'); check('a course page has its header and no screens', [c.ev(s, "!!document.getElementById('nexus-ext-chrome').shadowRoot.querySelector('.cheader h1')"), holds(s)[0]], [True, False])
    c.send('Page.bringToFront', session=s); c.press(s, 'k', modifiers=2); check('Ctrl+K opens the palette there', until(s, "!!document.getElementById('nexus-ext-palette')?.shadowRoot.querySelector('input[type=search]')"))
    c.ev(s, "(()=>{const i=document.getElementById('nexus-ext-palette').shadowRoot.querySelector('input');i.value='Task';i.dispatchEvent(new Event('input'))})()"); check('and finds assignments', c.ev(s, "document.getElementById('nexus-ext-palette').shadowRoot.querySelectorAll('[role=option]').length>=5"))
    s = open_('/home', '#nexus-ext-workspace'); check('the home page has the screens in Nexus\'s own frame, and none in the page', [until(s, "!!document.getElementById('nexus-ext-workspace')?.shadowRoot.querySelector('main h1')"), holds(s)[0]], [True, False])
    # "Are you sure?" inside the frame is Nexus's own question: not every browser lets a frame show the browser's
    hit = lambda label, within='': c.ev(s, "(()=>{const b=[...%s.querySelectorAll('%s button')].find((x)=>x.textContent==='%s');if(!b)return false;b.click();return true})()" % (STU, within, label)); size = lambda: c.ev(c.worker(ext), "chrome.storage.local.get('nx:settings').then((r)=>r['nx:settings'].themeId)")
    look(themeId='nexus-dark'); s = open_('/home#nexus/settings?%7B%22tab%22%3A%22general%22%7D', '#nexus-ext-workspace'); until(s, "[...(%s?.querySelectorAll('button')||[])].some((b)=>b.textContent==='Reset all settings')" % STU)
    hit('Reset all settings'); check('a question is asked in Nexus itself, ready for the keyboard', until(s, "%s?.querySelector('.question [role=alertdialog]')?.textContent.includes('Reset all your settings')&&%s.activeElement?.textContent==='OK'" % (STU, STU)))
    if OUT: c.shot(s, os.path.join(OUT, 'parts-question.png'))
    hit('Cancel', '.question'); time.sleep(.6); check('a no changes nothing', [size(), until(s, "!%s.querySelector('.question')" % STU)], ['nexus-dark', True])
    hit('Reset all settings'); until(s, "!!%s?.querySelector('.question')" % STU); hit('OK', '.question'); check('a yes does it', any(size() != 'nexus-dark' or time.sleep(.2) for _ in range(20)))
    look()
    s = open_('/calendar'); c.ev(s, "history.pushState(null,'','/home')"); check('Schoology going to its home page without a reload brings the workspace', until(s, "!!document.getElementById('nexus-ext-workspace')?.shadowRoot.querySelector('main h1')"))
    s = open_('/grades/grades'); check('the grade report has its panel and no screens', holds(s)[:3], [False, False, True])
    look(mode='enhanced'); s = open_('/user/12345/info'); c.ev(s, "(()=>{%sL.querySelector('[aria-label=Customize]').click()})()" % IN); check('Enhanced: Customize in the corner opens Studio too', until(s, "!!(%s)?.querySelector('.mk.full')" % STU))
    look(onboarded=False, onboardingStep=0); s = open_('/calendar', '#nexus-ext-welcome'); check('the welcome is drawn on any page', until(s, "document.getElementById('nexus-ext-welcome')?.shadowRoot.textContent.length>100"))
    look(); check('and goes when it is finished', until(s, "!document.getElementById('nexus-ext-welcome')"))
    # a tab nobody looks at
    s = open_('/home', '#nexus-ext-workspace'); until(s, "!!document.getElementById('nexus-ext-workspace')?.shadowRoot.querySelector('main h1')")
    fr = c.frame(s, 'workspace'); own = lambda js: c.send('Runtime.evaluate', {'expression': js, 'returnByValue': True, 'awaitPromise': True}, fr)['result'].get('value')
    own("(()=>{globalThis.__loads=0;const f=NexusModel.load;NexusModel.load=(...a)=>{__loads++;return f(...a)};globalThis.__hid=true;Object.defineProperty(document,'hidden',{configurable:true,get:()=>__hid})})()")
    for i in range(12): items[aid]['title'] = 'Changed %d' % i; put({'items': items}); time.sleep(.2)
    check('hidden: twelve changes in a row draw nothing yet', own('__loads'), 0)
    own("(()=>{__hid=false;document.dispatchEvent(new Event('visibilitychange'))})()"); time.sleep(.6); check('looked at: it catches up at once, one time', own('__loads'), 1)
    own("(()=>{__loads=0;__hid=true})()"); put({'items': {**items, 'zz': items[aid]}}); time.sleep(7); check('left hidden: it still catches up by itself', own('__loads'), 1)
    own("(()=>{__loads=0;__hid=true})()"); put({'nx:scope': 'test.schoology.com:%d|999' % PORT}); time.sleep(.5)
    check('hidden: another account is not waited for, and nothing of the last one stays', until(s, "!(document.getElementById('nexus-ext-workspace')?.shadowRoot?.textContent||'').includes('Course 1')", 2)); put({'nx:scope': seed['nx:scope']})
    # only the extension's own files, by name
    s = open_('/calendar'); ids = [e['params']['context']['id'] for e in c.events if e.get('method') == 'Runtime.executionContextCreated' and e.get('sessionId') == s and ext in e['params']['context']['origin']]
    check('nothing else can be asked for', c.send('Runtime.evaluate', {'expression': "Promise.all(['background','__proto__','src/offscreen.js',''].map((name)=>chrome.runtime.sendMessage({type:'nxParts',name}))).then((r)=>r.some((x)=>x&&x.ok))", 'contextId': ids[-1], 'returnByValue': True, 'awaitPromise': True}, s)['result'].get('value'), False)
finally: c.close(); srv.stop()
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
