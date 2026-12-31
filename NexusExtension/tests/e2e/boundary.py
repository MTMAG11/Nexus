#!/usr/bin/env python3
"""What a Schoology page can and cannot do to Nexus. The page here is hostile: its own scripts look for what Nexus shows, press its buttons, name other
accounts and embed its frames. Two invented students share the browser; their school is this script. A real Chrome, nothing leaves this computer.
Usage: tests/e2e/boundary.py [extension folder] [folder for pictures]"""
import json, os, shutil, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, '..', 'perf')]
import synth
from cdp import CDP
SRC = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else '.'); PORT = int(os.environ.get('NEXUS_E2E_PORT', '8443')); BASE = 'https://test.schoology.com:%d' % PORT
pkg = os.path.join(tempfile.mkdtemp(), 'x'); shutil.copytree(SRC, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
site = synth.build(courses=2, top=1, depth=1, per_folder=3); srv = synth.Site(site, latency=0, jitter=0, port=PORT); cid = site['courses'][0]['id']; aid = next(iter(site['assignments']))
HOST = 'test.schoology.com:%d' % PORT; ANN, BEN, EVE = '12345', '67890', '55555'; SCOPE = lambda u: '%s|%s' % (HOST, u)
SECRET = 'my private note 7731'; OTHER = 'ben wrote this 9902'
page_for = lambda user, extra='': '<html><body><div id="header"><a class="profile" href="/user/%s/info">A Student</a></div><div id="body"><p>School page</p>%s</div></body></html>' % (user, extra)
def signed_in(user):      # what the school's own server says, on every page of it
    srv.extra.update({p: page_for(user) if user else '<html><body><form><input type="password"></form></body></html>' for p in ('/calendar', '/user/me/info', '/assignment-list')})
    srv.who = user
checks = failures = 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
# The school's home page says who is signed in. Two things can go wrong with it, one at a time: another student, or no answer at all.
H = srv.srv.RequestHandlerClass; plain = H.do_GET; srv.who = ANN; srv.down = False; srv.answer = ''      # or: 'busy' (refuses everybody), 'away' (sends people to a sign-in elsewhere), 'silent' (names nobody)
def do_GET(self):
    if self.path.split('?')[0] == '/home':
        if srv.answer == 'busy': return self.reply(403, 'too many', 'text/html', delay=False)
        if srv.answer == 'away': self.send_response(302); self.send_header('Location', 'https://signin.example.org/'); self.send_header('Content-Length', '0'); self.end_headers(); return
        if srv.answer == 'silent': return self.reply(200, '<html><body><div id="body">Welcome</div></body></html>', 'text/html', delay=False)
        if srv.down: return self.reply(503, 'later', 'text/html', delay=False)
        return self.reply(200, page_for(srv.who) if srv.who else '<html><body><form><input type="password"></form></body></html>', 'text/html', delay=False)
    return plain(self)
H.do_GET = do_GET
c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; sw = c.worker(ext); now = int(time.time() * 1000); BASEX = 'chrome-extension://%s/' % ext
    BAD = '<img src=x onerror="window.__owned=1"><script>window.__owned=1</script>Essay'
    items = {a['id']: {'schoologyId': a['id'], 'title': a['title'], 'courseId': a['course'], 'courseName': 'Course', 'due': time.strftime('%Y-%m-%dT%H:%M', time.localtime(now / 1000 + 86400)), 'url': BASE + '/assignment/' + a['id'], 'kind': 'assignment', 'seenAt': now} for a in site['assignments'].values()}
    items[aid]['title'] = BAD; items[aid]['description'] = BAD
    data = lambda text: {'notes': {'a:' + aid: {'text': text, 'at': now}}, 'gradeHistory': [{'c': cid, 'p': '', 'at': now - 9000, 'pct': 91.5, 'src': 'schoology'}]}
    put = lambda v: c.ev(sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(v)); get = lambda k: c.ev(sw, 'chrome.storage.local.get(%s).then((r)=>r[%s]??null)' % (json.dumps(k), json.dumps(k)))
    put({'items': items, 'courses': [{'id': x['id'], 'name': x['name'] + BAD, 'section': x['section']} for x in site['courses']], 'origin': BASE, 'nx:scope': SCOPE(ANN), 'nx:idHosts': {HOST: True},
         'lastSync': {'at': now, 'status': 'done', 'mode': 'quick', 'new': 0, 'changed': 0}, 'nx:data:' + SCOPE(ANN): data(SECRET), 'nx:data:' + SCOPE(BEN): data(OTHER),
         'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': 'midnight', 'features': {'gradeHistory': True, 'notes': True}}}); signed_in(ANN)
    late = lambda: c.ev(sw, "chrome.storage.session.get('nx:said').then((r)=>{for(const v of Object.values(r['nx:said']||{}))v.at-=6*60000;return chrome.storage.session.set(r)}).then(()=>1)")      # six minutes go by
    forget = lambda: c.ev(sw, "chrome.storage.session.remove('nx:said').then(()=>1)")
    def open_(path, wait='#nexus-ext-rail,#nexus-ext-workspace'):
        s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s); c.send('Runtime.enable', session=s); c.send('Page.navigate', {'url': BASE + path}, session=s)
        if wait: until(lambda: c.ev(s, "!!document.querySelector('%s')" % wait, raw=True)); 
        return s
    def until(f, limit=8):
        end = time.time() + limit
        while time.time() < end:
            try:
                if f(): return True
            except RuntimeError: pass
            time.sleep(.06)
        return False
    def script(s, js):      # as the extension's script on the page: the most a page could reach by breaking into it
        return c.send('Runtime.evaluate', {'expression': js, 'contextId': c.world(s), 'returnByValue': True, 'awaitPromise': True}, s)['result'].get('value')
    W = "document.getElementById('nexus-ext-workspace')?.shadowRoot"; text = lambda s: c.ev(s, "%s?.body?.innerText" % W) or ''
    drawn = lambda s: until(lambda: c.ev(s, "!!%s?.querySelector('main h1')" % W))

    # ---- what is on the page is not the page's
    s = open_('/home', '#nexus-ext-workspace'); check('Nexus is drawn for its student', drawn(s)); time.sleep(.6)

    c.ev(s, "location.hash='#nexus/library?'+encodeURIComponent(JSON.stringify({tab:'notes'}));0", raw=True); time.sleep(.8)
    SPY = """(()=>{const all=[],walk=(n)=>{for(const e of n.querySelectorAll('*')){all.push(e.outerHTML?.length<9000?e.outerHTML:e.tagName);if(e.shadowRoot)walk(e.shadowRoot);try{if(e.contentDocument)walk(e.contentDocument)}catch(_){}}};walk(document);
      const hosts=[...document.querySelectorAll('[id^=nexus-ext]')];return {hosts:hosts.length,open:hosts.filter((h)=>h.shadowRoot).length,iframes:document.querySelectorAll('iframe').length,text:document.documentElement.outerHTML+all.join('')+document.documentElement.innerText}})()"""
    r = c.ev(s, SPY, raw=True); check('the page finds the places, and nothing in them', [r['hosts'] > 0, r['open'], r['iframes'], any(w in r['text'] for w in (SECRET, OTHER, '91.5'))], [True, 0, 0, False])
    check('nor through the windows of its frames', c.ev(s, "(()=>{let got=0;for(let i=0;i<window.length;i++){try{if(window[i].document)got++}catch(_){}try{if(window[i].NexusFrame||window[i].chrome)got++}catch(_){}}return [window.length,got]})()", raw=True), [0, 0])
    check('none of the extension\'s own things are the page\'s to call', c.ev(s, "[typeof window.__nexusRoots,typeof window.__nexusController,typeof window.NexusStore,typeof chrome?.storage,typeof chrome?.runtime?.sendMessage]", raw=True), ['undefined'] * 5)
    c.ev(s, """(()=>{for(const m of [{type:'start',view:'notes'},{type:'go',view:'settings'},{type:'customize'},'nexus-frame','here',{type:'nxEraseAll'}])for(let i=0;i<window.length;i++)window[i].postMessage(m,'*');
      for(const h of document.querySelectorAll('[id^=nexus-ext]')){h.click();for(const t of ['pointerdown','click','keydown'])h.dispatchEvent(new (t==='keydown'?KeyboardEvent:MouseEvent)(t,{bubbles:true,composed:true,key:'k',ctrlKey:true}))}
      for(const t of [window,document,document.body])t.dispatchEvent(new KeyboardEvent('keydown',{key:'k',ctrlKey:true,bubbles:true}))})()""", raw=True); time.sleep(.5)
    check('messages, clicks and keys the page makes up open and change nothing', [c.ev(s, "!!document.getElementById('nexus-ext-palette')", raw=True), len(get('nx:data:' + SCOPE(ANN))['notes']), get('nx:settings')['themeId']], [False, 1, 'midnight'])
    s2 = open_('/calendar'); c.send('Page.bringToFront', session=s2); c.press(s2, 'k', modifiers=2); check('the student\'s own keys still do', until(lambda: c.ev(s2, "!!document.getElementById('nexus-ext-palette')", raw=True)))

    check('while the student reads the note there', until(lambda: c.ev(s, "[...%s.querySelectorAll('textarea')].some((x)=>x.value===%s)" % (W, json.dumps(SECRET)))))
    # ---- the script on the page is given little
    check('it cannot open what is stored', script(s, "Promise.all(['local','session'].map((a)=>Promise.resolve().then(()=>chrome.storage[a].get(null)).then((r)=>'read '+Object.keys(r).length,()=>'refused')))"), ['refused', 'refused'])
    known = script(s, "chrome.runtime.sendMessage({type:'nxRead',userId:'%s',keys:['items','courses','nx:data:%s','nx:data:%s','nx:account','nx:settings','nx:deskFacts','nx:cal:%s']}).then((r)=>JSON.stringify(r.values))" % (ANN, SCOPE(ANN), SCOPE(BEN), SCOPE(ANN)))
    check('it hears that there is a note, not what it says, and no history', [SECRET in known, OTHER in known, '91.5' in known, 'nx:account' in known, aid in known], [False, False, False, False, True])
    own_only = ['nxBackup', 'nxBackupRead', 'nxRestore', 'nxEraseAll', 'nxAccount', 'nxDeskSync', 'nxBackground', 'startSync', 'cancelSync', 'nxClearCollected', 'nxCal', 'nxSnapshot', 'nxFacts', 'nxRestart', 'nxShare', 'nxGrades', 'nxIndex', 'nxAdoptLegacy', 'tabFetch', 'whoami']
    check('nothing private or lasting can be asked for by it', script(s, "Promise.all(%s.map((type)=>chrome.runtime.sendMessage({type,userId:'%s',action:'now',op:'saveEvent',text:'{}'}).then((r)=>r&&r.ok?type:0,()=>0))).then((r)=>r.filter(Boolean))" % (json.dumps(own_only), ANN)), [])
    check('it writes no note, and no setting but its own three', script(s, "Promise.all([{type:'nxOp',name:'setNote',args:{key:'a:1',text:'x'},userId:'%s'},{type:'nxSettings',patch:{features:{desk:true}}},{type:'nxSettings',reset:true},{type:'nxSettings',patch:{agreement:{v:0,at:0}}}].map((m)=>chrome.runtime.sendMessage(m).then((r)=>!!(r&&r.ok),()=>false)))" % ANN), [False] * 4)
    spent = script(s, "chrome.runtime.sendMessage({type:'nxFrameOpen',kind:'workspace',userId:'%s'}).then(async(r)=>[r.ok,await chrome.runtime.sendMessage({type:'nxFrameHello',id:r.id}).then((x)=>!!(x&&x.ok),()=>false)])" % ANN); check('a ticket is of use to a frame only', spent, [True, False])

    # ---- frames without a ticket
    def embed(s, url):      # where it ended up, how much it says, how many buttons
        n = len(c.events); c.ev(s, "(()=>{const f=document.createElement('iframe');f.src=%s;document.body.append(f)})()" % json.dumps(url), raw=True); time.sleep(1.2); c.ev(s, '0', raw=True)
        for e in reversed(c.events[n:]):
            if e.get('method') == 'Target.attachedToTarget' and e.get('sessionId') == s and e['params']['targetInfo']['type'] == 'iframe':
                return c.send('Runtime.evaluate', {'expression': "[location.protocol+location.pathname,document.body?document.body.innerText.trim().length:0,document.querySelectorAll('button').length].join('|')", 'returnByValue': True}, e['params']['sessionId'])['result'].get('value')
        return None
    c.ev(s2, "0"); c.frame(s2, 'palette')
    check('a frame the page puts there itself stays empty', [embed(s2, BASEX + 'src/app/frame.html'), embed(s2, BASEX + 'src/app/frame.html?1#' + 'ab' * 18)], ['chrome-extension:/src/app/frame.html|0|0'] * 2)
    check('and no other page of the extension can be put there', [str(embed(s2, BASEX + p)).startswith('chrome-extension:') for p in ('src/app/app.html', 'src/popup.html', 'src/manage.html', 'src/desk.html')], [False] * 4)

    # ---- whose page is it
    s3 = open_('/calendar'); srv.extra['/calendar'] = page_for(EVE); s3 = open_('/calendar'); time.sleep(1.5)
    check('a page that names somebody else changes nothing: the school is asked', [get('nx:scope'), get('nx:data:' + SCOPE(EVE)), bool(get('items'))], [SCOPE(ANN), None, True])
    check('and it is told nothing of the student who is signed in', script(s3, "chrome.runtime.sendMessage({type:'nxRead',userId:'%s',keys:['items','courses','nx:data:%s','nx:data:%s']}).then((r)=>Object.keys(r.values))" % (EVE, SCOPE(ANN), SCOPE(EVE))), [])
    check('what it says it saw is not kept', [script(s3, "chrome.runtime.sendMessage({type:'scanned',userId:'%s',result:{pageType:'home',course:'',items:[{schoologyId:'900001',title:'Planted',url:'%s/assignment/900001'}],warnings:[],parserVersion:'1.2'}}).then(()=>1,()=>1)" % (EVE, BASE)), '900001' in json.dumps(get('items'))], [1, False])
    script(s3, "chrome.runtime.sendMessage({type:'nxOp',name:'toggleComplete',args:{id:'%s',done:true},userId:'%s'}).then(()=>1,()=>1)" % (aid, EVE)); check('nor may it write under a name the school never gave', get('nx:data:' + SCOPE(EVE)), None)
    srv.down = True; forget(); srv.extra['/calendar'] = page_for(BEN); s3 = open_('/calendar'); time.sleep(1.5)
    check('while the school cannot be asked, no page changes the account', get('nx:scope'), SCOPE(ANN)); srv.down = False

    # ---- only the school's word, and only while it is new
    held = lambda s: c.ev(s, "!!%s?.querySelector('[data-held]')" % W)
    note = "chrome.runtime.sendMessage({type:'nxOp',name:'star',args:{id:'%s',on:%s},userId:'%s'}).then((r)=>!!(r&&r.ok),()=>false)"
    told = lambda s, u: script(s, "chrome.runtime.sendMessage({type:'nxRead',userId:'%s',keys:['items','courses','nx:data:%s','nx:scope']}).then((r)=>Object.keys(r.values).filter((k)=>k!=='nx:scope'))" % (u, SCOPE(u)))
    srv.extra['/calendar'] = page_for(ANN); s = open_('/home', '#nexus-ext-workspace'); check('with the school\'s word the student has everything again', [drawn(s), len(told(s, ANN)) > 0], [True, True])
    late(); srv.down = True; s8 = open_('/calendar'); time.sleep(1); check('the account that was open before is not opened for a page on that ground', [told(s8, ANN), script(s8, note % (aid, 'true', ANN)), get('nx:locked')], [[], False, None])
    check('a page that was let in before may not save or read either while the school is away', [script(s, note % (aid, 'true', ANN)), told(s, ANN), aid in (get('nx:data:' + SCOPE(ANN)).get('starred') or {})], [False, [], False])
    check('and what was open in it is covered, not thrown away', until(lambda: held(s) and 'Course 1' not in text(s), 12))
    if len(sys.argv) > 2: time.sleep(1); c.shot(s, os.path.join(sys.argv[2], 'boundary-held-page.png'))
    s9 = open_('/home', '#nexus-ext-workspace'); check('a home page opened meanwhile says that it cannot tell, and shows nothing', [until(lambda: 'cannot tell which account' in text(s9) or 'different Schoology account' in text(s9), 20), 'Course 1' in text(s9)], [True, False])
    srv.down = False; c.ev(s9, "location.reload();0", raw=True); check('once the school answers, everything is there', until(lambda: 'Course 1' in text(s9), 15)); c.send('Page.bringToFront', session=s); check('also in the page that was covered, by itself', until(lambda: not held(s) and 'Course 1' in text(s), 15))
    srv.answer = 'silent'; late(); s8 = open_('/calendar'); time.sleep(1); check('a school that names nobody opens nothing, whatever the page says', [told(s8, ANN), script(s8, note % (aid, 'false', ANN))], [[], False])
    srv.answer = 'busy'; late(); s8 = open_('/calendar'); time.sleep(1); check('a school that is busy has signed nobody out, and opens nothing either', [told(s8, ANN), get('nx:locked'), get('nx:scope')], [[], None, SCOPE(ANN)]); srv.answer = ''
    late(); s8 = open_('/calendar'); told(s8, ANN); check('an account used here earlier gets nothing written while another is signed in', [script(s8, note % (aid, 'true', BEN)), aid in (get('nx:data:' + SCOPE(BEN)).get('starred') or {})], [False, False])
    srv.who = BEN; late(); s8 = open_('/calendar'); time.sleep(1.2); check('a page that still names the one before, after another signed in, closes what was open', [told(s8, ANN), until(lambda: get('nx:locked') is True)], [[], True])
    signed_in(ANN); s8 = open_('/home', '#nexus-ext-workspace'); until(lambda: not get('nx:locked')); mine_ = c.attach(c.send('Target.createTarget', {'url': BASEX + 'src/app/app.html'})['targetId']); has = lambda: 'Course 1' in (c.ev(mine_, "document.body.innerText", raw=True) or '')
    check('the extension\'s own page shows the student who is signed in', until(has, 12)); srv.answer = 'away'; late(); c.ev(mine_, "location.reload();0", raw=True)
    check('and closes when the school sends everybody to its sign-in, also one on another site', until(lambda: get('nx:locked') is True and not has(), 12)); srv.answer = ''
    # ---- the extension's own page and its button: no Schoology page around them says whose they are, so nothing is there before the school has said it
    signed_in(ANN); s8 = open_('/home', '#nexus-ext-workspace'); until(lambda: not get('nx:locked'))
    page_ = lambda path='src/app/app.html': c.attach(c.send('Target.createTarget', {'url': BASEX + path})['targetId']); words = lambda x: c.ev(x, "document.body?document.body.innerText:''", raw=True) or ''
    m1 = page_(); check('opened by the student who is signed in, it has everything', until(lambda: 'Course 1' in words(m1), 12))
    forget(); srv.down = True; time.sleep(.3); m2 = page_(); seen = []; end = time.time() + 9
    while time.time() < end: seen.append('Course 1' in words(m2) or SECRET in words(m2)); time.sleep(.05)
    check('opened while the school cannot be asked, it shows nothing at any moment, and says why', [any(seen), 'cannot tell which account' in words(m2)], [False, True])
    check('one that was open is covered at once, and nothing of it can be pressed', [until(lambda: 'Course 1' not in words(m1), 2), c.ev(m1, "[...document.querySelectorAll('#root>:not(.nx-held)')].every((x)=>x.inert)", raw=True)], [True, True]); m3 = page_('src/popup.html'); time.sleep(1.5); check('the button\'s window does not say how much work there is', 'assignment' in words(m3).replace('Assignments', ''), False)
    srv.down = False; c.send('Page.bringToFront', session=m2); check('looked at again once the school answers, it opens by itself', until(lambda: 'Course 1' in words(m2), 15))
    # ---- something half written when the school's word runs out
    DRAFT = 'half a thought 5520'; box = lambda m: "document.querySelector('.modal textarea,.page textarea')"
    c.send('Page.bringToFront', session=m1); until(lambda: 'Course 1' in words(m1), 15); c.ev(m1, "location.hash='library?'+encodeURIComponent(JSON.stringify({tab:'notes'}));0", raw=True); until(lambda: SECRET in c.ev(m1, "[...document.querySelectorAll('textarea')].map((x)=>x.value).join()", raw=True))
    write = lambda m, t: c.ev(m, "(()=>{const x=[...document.querySelectorAll('textarea')].find((x)=>x.offsetParent);x.focus();x.value=%s;x.dispatchEvent(new Event('input',{bubbles:true}));return x.value})()" % json.dumps(t), raw=True); value = lambda m: c.ev(m, "[...document.querySelectorAll('textarea')].map((x)=>x.value).join()", raw=True)
    op = lambda m, t: c.ev(m, "(()=>{window.__r=0;window.__nexusStand.send({type:'nxOp',name:'setNote',args:{key:'a:%s',text:%s}}).then((r)=>{window.__r=r.ok?'saved':'lost'});return 1})()" % (aid, json.dumps(t)), raw=True); kept_ = lambda u: get('nx:data:' + SCOPE(u))['notes']['a:' + aid]['text']
    write(m1, DRAFT); srv.down = True; forget(); check('covered, the words are still in the page and not on the screen', [until(lambda: 'cannot tell who is signed in' in words(m1)), DRAFT in value(m1), DRAFT in words(m1)], [True, True, False])
    srv.down = False; c.send('Page.bringToFront', session=m1); check('the same student: the words are where they were', [until(lambda: 'cannot tell' not in words(m1) and 'Course' in words(m1), 15), DRAFT in value(m1), kept_(ANN)], [True, True, SECRET])
    srv.down = True; late(); op(m1, DRAFT); check('saving meanwhile waits, and says so', [until(lambda: 'Not saved yet' in words(m1), 12), kept_(ANN), c.ev(m1, 'window.__r', raw=True)], [True, SECRET, 0])
    if len(sys.argv) > 2: time.sleep(1); c.shot(m1, os.path.join(sys.argv[2], 'boundary-held.png'))
    srv.down = False; c.send('Page.bringToFront', session=m1); check('and is done for the same student', [until(lambda: kept_(ANN) == DRAFT, 15), until(lambda: c.ev(m1, 'window.__r', raw=True) == 'saved')], [True, True]); op(m1, SECRET); until(lambda: kept_(ANN) == SECRET)
    srv.down = True; late(); op(m1, DRAFT); until(lambda: 'Not saved yet' in words(m1), 12); srv.down = False; signed_in(BEN); c.send('Page.bringToFront', session=m1)
    check('for another student it is thrown away: not saved for either, not on the screen, not in the page', [until(lambda: c.ev(m1, 'window.__r', raw=True) == 'lost', 15), kept_(ANN), kept_(BEN), DRAFT in words(m1) + value(m1), SECRET in words(m1) + value(m1)], [True, SECRET, OTHER, False, False])
    # A page of ours that has one student on its screen, at the moment another one's account is open.
    signed_in(BEN); s8 = open_('/home', '#nexus-ext-workspace'); until(lambda: get('nx:scope') == SCOPE(BEN) and not get('nx:locked')); check('a late change from the first one\'s page is not written into the second one\'s', [c.ev(m1, "chrome.runtime.sendMessage({type:'nxOp',name:'setNote',args:{key:'a:%s',text:'wrong place'},as:'%s'}).then((r)=>[r.ok,r.code])" % (aid, SCOPE(ANN)), raw=True), kept_(ANN), kept_(BEN)], [[False, 'unproven'], SECRET, OTHER])
    check('nor is a backup made of the wrong one', c.ev(m1, "chrome.runtime.sendMessage({type:'nxBackup',as:'%s'}).then((r)=>[r.ok,!!r.text])" % SCOPE(ANN), raw=True), [False, False])
    signed_in(ANN); s8 = open_('/home', '#nexus-ext-workspace'); until(lambda: get('nx:scope') == SCOPE(ANN) and not get('nx:locked')); c.ev(m1, "location.hash='home';0", raw=True); until(lambda: 'Course 1' in words(m1), 15)
    # A sign-in page anywhere ends what was said, also when its answer is still on the way.
    c.send('Page.navigate', {'url': BASE + '/login?x=1'}, session=s8); check('a sign-in page opened in a tab ends the word at once', until(lambda: c.ev(sw, "chrome.storage.session.get('nx:said').then((r)=>!(r['nx:said']||{})['%s'])" % HOST) is True, 3)); time.sleep(.5)
    signed_in(ANN); s8 = open_('/home', '#nexus-ext-workspace'); until(lambda: get('nx:scope') == SCOPE(ANN) and not get('nx:locked')); until(lambda: 'Course 1' in words(m1), 15)
    signed_in(None); forget(); m4 = page_(); check('after the session ran out nothing opens, and what was open closes', [until(lambda: get('nx:locked') is True), until(lambda: not any('Course 1' in words(x) for x in (m1, m2, m4)))], [True, True])
    # Signing out may end on another site, without one more page of the school's.
    signed_in(ANN); s8 = open_('/home', '#nexus-ext-workspace'); until(lambda: not get('nx:locked')); check('signed in again it is all there', until(lambda: 'Course 1' in words(m1), 15))
    signed_in(None); c.send('Page.navigate', {'url': 'data:text/html,elsewhere'}, session=s8); check('leaving the school signed out closes everything at once, though it was named a moment ago', [until(lambda: get('nx:locked') is True), until(lambda: 'Course 1' not in words(m1))], [True, True])
    signed_in(ANN); s8 = open_('/home', '#nexus-ext-workspace'); until(lambda: not get('nx:locked')); c.ev(s8, "(()=>{const a=document.createElement('a');a.href='/logout?x=1';a.textContent='Out';a.id='out';a.style='position:fixed;left:0;top:0;width:90px;height:40px;z-index:2147483647;background:#fff';a.addEventListener('click',(e)=>e.preventDefault());document.documentElement.append(a)})()", raw=True)
    c.send('Page.bringToFront', session=s8); [c.send('Input.dispatchMouseEvent', {'type': t, 'x': 20, 'y': 15, 'button': 'left', 'clickCount': 1}, session=s8) for t in ('mousePressed', 'mouseReleased')]; check('pressing Sign out closes it before the school has answered', until(lambda: get('nx:locked') is True, 3))
    for x in (m1, m2, m3, m4): c.ev(x, "window.close()", raw=True)
    signed_in(ANN); s = open_('/home', '#nexus-ext-workspace'); until(lambda: not get('nx:locked')); check('nothing of the student\'s was lost by any of it', [until(lambda: get('nx:scope') == SCOPE(ANN)), get('nx:data:' + SCOPE(ANN))['notes']['a:' + aid]['text'], len(get('nx:data:' + SCOPE(ANN))['gradeHistory'])], [True, SECRET, 1]); drawn(s)
    until(lambda: get('items') and not (get('sync') or {}).get('running'))

    # ---- the other student signs in on the same computer
    mine = {**get('items'), 'x': {'seenAt': 1, 'title': 'only the first one has this'}}; c.ev(sw, 'chrome.storage.local.set({items:%s}).then(()=>1)' % json.dumps(mine)); swapped = int(time.time() * 1000)
    signed_in(BEN); s4 = open_('/home', '#nexus-ext-workspace'); check('the next student is found by asking the school', until(lambda: get('nx:scope') == SCOPE(BEN))); drawn(s4); time.sleep(.5)
    # Both are in the same classes, and the second one's own reading begins at once: whatever is there has to have been read since.
    until(lambda: get('items') and not (get('sync') or {}).get('running'))
    check('nothing the first one read or wrote is there', [all(v.get('seenAt', 0) >= swapped for v in (get('items') or {}).values()), SECRET in text(s4), get('nx:data:' + SCOPE(ANN))['notes']['a:' + aid]['text'] == SECRET], [True, False, True])
    check('a tab left open for the first shows nothing of the second', until(lambda: OTHER not in text(s) and 'Course 1' not in text(s)))
    known = script(s, "chrome.runtime.sendMessage({type:'nxRead',userId:'%s',keys:['items','courses','nx:data:%s','nx:data:%s']}).then((r)=>JSON.stringify(r.values))" % (ANN, SCOPE(ANN), SCOPE(BEN))); check('and its script is told nothing either', known, '{}')
    # ---- signing out, and a session that ran out
    signed_in(None); s5 = open_('/login', ''); check('signing out closes what was open', until(lambda: get('nx:locked') is True)); check('nothing is on the screen of a page still open', until(lambda: not any(w in text(s4) for w in (OTHER, 'Course 1'))))
    srv.extra['/calendar'] = page_for(BEN); s6 = open_('/calendar'); time.sleep(1.5); check('a page that only says somebody is signed in does not open it again', get('nx:locked'), True)
    signed_in(ANN); s7 = open_('/home', '#nexus-ext-workspace'); check('the first student signs in again, and has everything', [until(lambda: get('nx:scope') == SCOPE(ANN) and not get('nx:locked')), get('nx:data:' + SCOPE(ANN))['notes']['a:' + aid]['text'], len(get('nx:data:' + SCOPE(ANN))['gradeHistory'])], [True, SECRET, 1])

    # ---- files from somebody else, on the extension's own page
    own = c.attach(c.send('Target.createTarget', {'url': BASEX + 'src/app/app.html'})['targetId']); until(lambda: c.ev(own, "!!document.querySelector('.nx .main,.nx .page')", raw=True))
    tell = lambda m: c.ev(own, 'chrome.runtime.sendMessage(%s)' % json.dumps(m), raw=True); good = json.loads(tell({'type': 'nxBackup'})['text'])
    evil = json.loads(json.dumps(good)); a0 = evil['accounts'][0]; a0['data']['bookmarks'] = [{'title': BAD, 'url': 'javascript:window.__owned=1', 'at': now}, {'title': 'x', 'url': 'data:text/html,<script>1</script>', 'at': now}]
    a0['data'].setdefault('courses', {})[cid] = {'cover': 'https://evil.example/p.svg"onload="x', 'colorHex': 'red;background:url(//evil.example)', 'nickname': BAD}; a0['images'] = {'ab' * 12: 'data:image/svg+xml;base64,PHN2Zy8+'}
    evil['background'] = 'https://evil.example/track.png'; evil['settings']['customThemes'] = [{'id': 'theme-evil1', 'name': BAD, 'colors': {'bg': 'url(https://evil.example/x)', 'accent': 'red}body{display:none'}, 'css': '@import "https://evil.example"'}]
    back = tell({'type': 'nxRestore', 'text': json.dumps(evil), 'prefer': 'file'}); kept = c.ev(own, "chrome.storage.local.get(null).then((r)=>JSON.stringify(r))", raw=True)
    check('a made-up backup is taken apart: no script address, no foreign picture, no style that reaches out', [w in kept for w in ('javascript:window', 'data:text/html', 'svg+xml', 'evil.example')], [False] * 4)
    check('and one with a poisoned shape is refused whole', tell({'type': 'nxRestore', 'text': json.dumps(good).replace('"accounts":', '"__proto__":{"x":1},"accounts":', 1), 'prefer': 'file'})['ok'] if '"accounts":' in json.dumps(good) else None, False)
    c.ev(own, "location.reload()", raw=True); until(lambda: c.ev(own, "!!document.querySelector('.nx .main,.nx .page')", raw=True)); time.sleep(.6); check('after it, nothing has run anywhere', [c.ev(own, "window.__owned||0", raw=True), c.ev(own, "document.querySelectorAll('.nx script,.nx [onerror],.nx [onload]').length", raw=True)], [0, 0])
    check('the note is still there', get('nx:data:' + SCOPE(ANN))['notes']['a:' + aid]['text'], SECRET)
finally: c.close(); srv.stop()
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
