#!/usr/bin/env python3
"""The optional Nexus service as a student uses it: two real Chromes, the service of Cloud/ on this computer with an empty database, an invented school.
Accounts and sealed sync, feedback, the theme gallery, school schedules. Needs `npm ci` in Cloud/. Usage: tests/e2e/service.py [folder for pictures]"""
import json, os, shutil, subprocess, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE]
from cdp import CDP
ROOT = os.path.abspath(HERE + '/../..'); OUT = sys.argv[1] if len(sys.argv) > 1 else ''
pkg = os.path.join(tempfile.mkdtemp(), 'x'); shutil.copytree(ROOT, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
checks = failures = 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
srv = subprocess.Popen(['node', 'test/serve.mjs'], cwd=ROOT + '/../Cloud', stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
def ask(word): srv.stdin.write(word + '\n'); srv.stdin.flush(); return srv.stdout.readline().strip()
class Browser:
    def __init__(self, name, theme):
        self.name = name; self.c = c = CDP(tempfile.mkdtemp()); self.ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; self.sw = c.worker(self.ext); c.vouch = True; now = int(time.time() * 1000)
        self.put({'items': {}, 'courses': [{'id': '77001', 'name': 'Biology', 'section': '1'}, {'id': '77002', 'name': 'Art', 'section': '2'}], 'origin': 'https://demo.schoology.com', 'nx:scope': 'demo.schoology.com|4242', 'lastSync': {'at': now, 'status': 'done', 'mode': 'quick', 'new': 0, 'changed': 0, 'unchanged': 0}, 'autoAt': now,
                  'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': theme}})
        self.s = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % self.ext})['targetId']); c.send('Page.enable', session=self.s); c.send('Emulation.setFocusEmulationEnabled', {'enabled': True}, self.s)
        self.until("!!document.querySelector('.nx .main,.nx .page')"); self.js("window.__asked=[];window.confirm=(t)=>{__asked.push(t);return true};0"); self.js("NexusUtil&&1")
    def put(self, v): return self.c.ev(self.sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(v))
    def js(self, x): return self.c.ev(self.s, x)
    def get(self, key): return self.c.ev(self.s, "chrome.storage.local.get('%s').then((r)=>r['%s']??null)" % (key, key))
    def until(self, js, limit=12):
        end = time.time() + limit
        while time.time() < end:
            try:
                if self.js('!!(%s)' % js): return True
            except RuntimeError: pass
            time.sleep(.1)
        return False
    def view(self, view, **p): self.js("location.hash=%s;0" % json.dumps('#' + view + ('?' + json.dumps(p) if p else ''))); time.sleep(.25)
    def press(self, text, where='.nx'): return self.js("(()=>{const b=[...document.querySelectorAll('%s button')].find((x)=>x.offsetParent&&x.textContent.trim()===%s);if(!b)return false;b.focus();b.click();return true})()" % (where, json.dumps(text)))
    def fill(self, label, text, where='.nx'): return self.js("(()=>{const l=[...document.querySelectorAll('%s label')].find((x)=>x.textContent.startsWith(%s)),i=l&&(l.querySelector('input,textarea')||document.getElementById(l.htmlFor));if(!i)return false;i.value=%s;i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new Event('change',{bubbles:true}));return true})()" % (where, json.dumps(label), json.dumps(text)))
    def has(self, text, limit=12): return self.until("document.body.innerText.includes(%s)" % json.dumps(text), limit)
    def shot(self, name):
        if OUT: time.sleep(.5); self.c.shot(self.s, os.path.join(OUT, 'service-%s-%s.png' % (name, self.name)))
    def prove(self, code, wrong=None):      # what could shut the student out asks for the recovery code, when it was not given a moment ago
        if not self.until("[...document.querySelectorAll('.modal h2,.modal h3,.modal b')].some((x)=>x.textContent==='Enter your recovery code')||(document.querySelector('.modal')?.textContent||'').includes('Enter your recovery code')", 3): return False
        for t in [w for w in (wrong, code) if w]:
            self.js("(()=>{const i=document.querySelector('.modal textarea');i.value=%s;i.dispatchEvent(new Event('input',{bubbles:true}))})()" % json.dumps(t)); self.press('Continue', '.modal')
            if t == wrong: self.refused = self.until("document.querySelector('.modal [role=status]').textContent.length>5")
        return self.until("!document.querySelector('.modal textarea')")
    def tell(self, **m): return self.js('chrome.runtime.sendMessage(%s)' % json.dumps(m))
a = b = None
try:
    check('the service is up', srv.stdout.readline().strip(), 'ready')
    a = Browser('a', 'midnight'); b = Browser('b', 'system')
    a.view('settings', tab='about'); check('before it is open, no account is on the screen', a.js("[...document.querySelectorAll('.nx button')].some((x)=>/^(Devices|What you published)$/.test(x.textContent.trim()))"), False)
    for x in (a, b):
        x.view('settings', tab='about'); x.js("[...document.querySelectorAll('.nx summary')].find((s)=>s.textContent==='Test service').click()"); x.fill('Address', 'http://localhost:8787'); x.press('Use this address'); check('a test address is taken: ' + x.name, x.until("[...document.querySelectorAll('.nx [role=tab],.nx button')].some((q)=>q.textContent.trim()==='Devices')"))
    a.view('settings', tab='devices'); check('what an account is, before there is one', a.has('The same Nexus everywhere')); a.shot('none'); check('making one', a.press('Make an account')); check('the recovery code is shown', a.until("document.querySelector('.bigcode')")); a.shot('code')
    code = a.js("document.querySelector('.bigcode').textContent"); check('it cannot be waved away before it is kept', a.js("[...document.querySelectorAll('.modal button')].find((x)=>x.textContent==='Done').disabled")); a.js("window.__saved='';const u=URL.createObjectURL;URL.createObjectURL=(b)=>{b.text().then((t)=>{__saved=t});return u.call(URL,b)};0"); a.press('Save as a file', '.modal'); check('it can be saved as a file', a.until('__saved.includes(%s)' % json.dumps(code)))
    a.js("document.querySelector('.modal input[type=checkbox]').click()"); a.press('Done', '.modal')
    check('then the devices are listed', a.has('This browser')); check('the code is nowhere in this browser', a.js("chrome.storage.local.get(null).then((r)=>JSON.stringify(r).includes(%s))" % json.dumps(code)), False); a.shot('devices')
    a.js("window.prompt=()=>'Desk at home';0"); any(a.press('Rename') or time.sleep(.2) for _ in range(40)); check('this browser can be given a name', a.has('Desk at home'))
    check('a code for another device', a.press('Add a device') and a.until("document.querySelector('.linkcode')")); link = a.js("document.querySelector('.linkcode').value"); a.shot('add'); a.press('×', '.modal')
    b.view('settings', tab='devices'); b.has('You have one already?'); b.fill('Code', link); b.press('Use this code'); check('the second browser is in', b.has('Last here')); b.shot('joined')
    check('and takes the look of the first, having none of its own', b.until("chrome.storage.local.get('nx:settings').then?1:0") and any(time.sleep(.3) or (b.get('nx:settings') or {}).get('themeId') == 'midnight' for _ in range(40)))
    used = a.tell(type='nxAccount', action='join', text=link); check('a used code opens nothing', used['ok'], False)
    # ---- feedback
    a.view('settings', tab='about'); check('feedback is offered', a.until("[...document.querySelectorAll('.nx button')].some((x)=>x.offsetParent&&x.textContent.trim()==='Send feedback')")); a.press('Send feedback'); a.until("document.querySelector('.modal textarea')"); a.fill('Your message', 'The clock on Home is an hour off.', '.modal')
    check('it takes words only', a.js("document.querySelectorAll('.modal input[type=file]').length"), 0); a.shot('feedback'); a.press('Send', '.modal'); a.has('It arrived'); a.press('Done', '.modal'); check('sent, and the box is gone', a.until("!document.querySelector('.modal')&&document.body.innerText.includes('The clock on Home')"))
    got = json.loads(ask('feedback')); check('it arrived once, with what was listed and nothing private', [len(got), got[0]['kind'], got[0]['product'], any(w in json.dumps(got) for w in ('4242', 'demo.schoology', 'Biology', '77001'))], [1, 'bug', 'extension', False])
    twice = {'id': 'ab' * 16, 'receipt': 'A' * 43, 'kind': 'feature', 'text': 'A second clock.'}; check('sent again after a lost answer, it is still one', [a.tell(type='nxFeedback', action='send', item=twice)['ok'], a.tell(type='nxFeedback', action='send', item=twice)['ok'], len(json.loads(ask('feedback')))], [True, True, 2])
    # ---- themes
    a.js("(async()=>{const t=JSON.parse(JSON.stringify(NexusThemes.builtin('midnight')));delete t.builtin;const v=NexusThemes.validate({...t,id:'theme-mine1',name:'Harbor at dusk',colors:{...t.colors,bg:'#101a26',accent:'#f0a35e'}});await chrome.runtime.sendMessage({type:'nxSettings',patch:{customThemes:[v.theme],themeId:'theme-mine1'}})})()"); time.sleep(.6)
    a.view('home'); a.until("[...document.querySelectorAll('.nx button')].some((x)=>x.textContent.trim()==='Customize')"); a.press('Customize'); a.until("document.querySelector('.mk')"); a.js("document.querySelector('.mklook').click()"); check('one of your own can be published', a.until("[...document.querySelectorAll('.nx button')].some((x)=>x.offsetParent&&x.textContent.trim()==='Publish')")); a.press('Publish'); a.until("document.querySelector('.modal.svc')"); a.js("[...document.querySelectorAll('.svctags input')].filter((x)=>['calm','ocean'].includes(x.value)).forEach((x)=>x.click())"); a.fill('Your creator name', 'Mika', '.modal'); a.press('Send it in', '.modal'); check('not without saying that it is yours', a.has('says it’s yours'))
    a.js("[...document.querySelectorAll('.modal input[type=checkbox]')].pop().click()"); a.shot('publish'); a.press('Send it in', '.modal'); check('sent for review', a.until("!document.querySelector('.modal.svc')"))
    b.view('home'); b.until("[...document.querySelectorAll('.nx button')].some((x)=>x.textContent.trim()==='Customize')"); b.press('Customize'); b.until("document.querySelector('.mk')"); b.press('Community'); check('nobody sees it before it was looked at', b.has('No themes here yet.')); ask('approve')
    b.press('Yours'); b.js("(()=>{const i=document.querySelector('.mkseek input');i.value='harbor';i.dispatchEvent(new Event('input',{bubbles:true}))})()"); b.press('Community'); time.sleep(.2)
    check('then it is found by its name', b.until("[...document.querySelectorAll('.mkcard')].some((x)=>x.textContent.includes('Harbor at dusk'))")); b.shot('gallery'); b.js("[...document.querySelectorAll('.mkcard')].find((x)=>x.textContent.includes('Harbor at dusk')).querySelector('.mkpick').click()"); check('it is seen large first', b.until("document.querySelector('.modal.svc .svcbig')")); b.shot('theme'); b.press('Use this theme', '.modal')
    check('then worn, as one of your own', any(time.sleep(.2) or any(t['name'] == 'Harbor at dusk' and t['id'] == (b.get('nx:settings') or {}).get('themeId') for t in (b.get('nx:settings') or {}).get('customThemes', [])) for _ in range(30)))
    for x in (a, b): x.press('Done'); x.until("!document.querySelector('.mk')")
    # ---- schools
    plan = a.js("(()=>{const t=NexusTimetable.starter({kind:'rotation',rotationLength:3,name:'Mine',start:'2026-08-25',end:'2027-06-01',periods:5});t.classes=[{id:'c1',name:'Secret class',colorHex:'#aa5500',room:'R99'}];t.periods[0].classID='c1';t.exceptions=[{id:'w',start:'2026-12-21',end:'2027-01-01',name:'Winter break',kind:'closed',rotation:'pause',createdAt:5},{id:'d',start:'2027-02-03',end:'2027-02-03',name:'Dentist visit',kind:'closed',rotation:'pause',createdAt:6}];const p=NexusTimetable.toPlan(t,{name:'Invented High School',city:'Springfield',region:'IL'},['w']),c=NexusSchoolPlan.check(p);return {ok:c.ok,errors:c.errors,plan:c.plan,text:JSON.stringify(c.plan)}})()")
    check('a school schedule carries days, bells and the ticked break, no class, room or day of one’s own', [plan['ok'], len(plan['plan']['days']), [w in plan['text'] for w in ('Winter break', 'Secret class', 'R99', 'Dentist')]], [True, 3, [True, False, False, False]])
    check('it is sent for review', a.tell(type='nxCommunity', action='publish', what='schedules', **{'as': 'demo.schoology.com|4242'}, item={'plan': plan['plan']})['ok']); ask('approve')
    b.view('settings', tab='schedule'); check('the setup offers to find a school', b.until("[...document.querySelectorAll('.nx button')].some((x)=>x.offsetParent&&x.textContent.trim()==='Find your school')")); b.press('Find your school'); b.until("document.querySelector('.modal input[type=search]')"); b.js("(()=>{const i=document.querySelector('.modal input[type=search]');i.value='invented';i.dispatchEvent(new Event('input',{bubbles:true}))})()"); check('found', b.has('Invented High School')); b.shot('school'); b.press('Look at it', '.modal'); check('its days are seen before it is used', b.has('Another student typed this in') and b.has('Winter break')); b.shot('school-days'); b.press('Use this schedule', '.modal'); b.press('Create schedule')
    check('and filled in, on the right day', b.has('Period 5') and b.js("/Today is Day|Winter break/.test(document.body.innerText)")); b.shot('schedule')
    a.view('home'); a.view('settings', tab='about'); a.until("[...document.querySelectorAll('.nx button')].some((x)=>x.textContent.trim()==='What you published')"); a.press('What you published'); check('what was published is listed', a.has('Invented High School') and a.has('Out for everyone')); check('with the name and what it gave', a.js("[...document.querySelectorAll('.modal .badge')].map((x)=>x.textContent)"), ['Theme maker', 'Helped a school']); a.shot('published')
    pass_ = a.js("[...document.querySelectorAll('.modal textarea')].map((x)=>x.value).find((x)=>x.startsWith('nxc1.'))"); check('the creator code is in no storage a page could be let into', a.js("chrome.storage.local.get(null).then((r)=>JSON.stringify(r).includes(%s))" % json.dumps(pass_.split('.')[2])), False)
    b.view('home'); b.view('settings', tab='about'); b.until("[...document.querySelectorAll('.nx button')].some((x)=>x.textContent.trim()==='What you published')"); b.press('What you published'); b.until("document.querySelector('.modal summary')"); b.js("document.querySelector('.modal summary').click()"); b.fill('Creator code', pass_, '.modal'); b.press('Use it', '.modal'); check('the code opens the same things in another browser', b.has('Harbor at dusk') and b.has('Out for everyone'))
    b.press('Take back', '.modal'); check('and something can be taken back there', b.until("document.querySelectorAll('.modal .list li').length===1")); b.press('×', '.modal'); a.press('×', '.modal')
    # ---- the end
    a.view('settings', tab='devices'); a.has('Last here'); a.press('Remove'); a.prove(code); check('a device taken off is told so and keeps everything', any(time.sleep(.3) or b.tell(type='nxAccount', action='now').get('removed') or not b.tell(type='nxAccount', action='status').get('signedIn') for _ in range(10)) and any(t['name'] == 'Harbor at dusk' for t in b.get('nx:settings')['customThemes']))
    b.view('home'); b.view('settings', tab='devices'); b.has('You have one already?'); b.fill('Code', code); b.press('Use this code'); check('the recovery code brings it back', b.has('Last here'))
    # the credentials are where no page's script can be given them, and a browser left signed in cannot take the account away by itself
    kept = a.js("chrome.storage.local.get(null).then((r)=>JSON.stringify(r))"); check('no key or token of the account is in the storage pages could be let into', [w in kept for w in ('"token"', '"master"', 'nx1.')], [False] * 3)
    a.view('home'); a.view('settings', tab='devices'); a.has('Last here'); a.press('Change the keys'); a.prove(code)
    check('the keys are changed: the other browser is out, with all it had', [any(time.sleep(.4) or not b.tell(type='nxAccount', action='now').get('ok') and not b.tell(type='nxAccount', action='status').get('signedIn') for _ in range(15)), any(t['name'] == 'Harbor at dusk' for t in b.get('nx:settings')['customThemes'])], [True, True])
    check('and this one goes on', any(time.sleep(.4) or a.tell(type='nxAccount', action='now').get('ok') for _ in range(10)))
    a.view('home'); a.view('settings', tab='devices'); a.has('Last here'); a.press('Delete the account'); a.prove(code); check('deleted: nothing here is lost', a.has('The same Nexus everywhere') and any(t['name'] == 'Harbor at dusk' for t in a.get('nx:settings')['customThemes']))
except Exception as e:
    failures += 1; print('FAIL stopped: %r' % e, flush=True)
    for x in (a, b):
        if x: x.shot('stopped'); print(x.name, '|', (x.js('document.body.innerText') or '')[-900:].replace('\n', ' / '))
finally:
    for x in (a, b):
        if x: x.c.close()
    try: srv.stdin.close(); srv.wait(8)
    except Exception: srv.kill()
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
