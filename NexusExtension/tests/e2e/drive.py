#!/usr/bin/env python3
"""Syncing through the student's own Google Drive, as a student does it: two real Chromes and a stand-in for Google on this computer (Cloud/test/google.mjs).
The same six digits on both, work both ways, a folder that was emptied, a browser that was removed, and the recovery code. Usage: tests/e2e/drive.py [folder for pictures]"""
import json, os, shutil, subprocess, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE]
from cdp import CDP
ROOT = os.path.abspath(HERE + '/../..'); OUT = sys.argv[1] if len(sys.argv) > 1 else ''; PORT = 8899
temp = tempfile.mkdtemp(); pkg = os.path.join(temp, 'x'); shutil.copytree(ROOT, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
# Chrome's own question for the permission cannot be answered by a test: in this copy the permission is there from the start.
m = json.load(open(pkg + '/manifest.json')); m['permissions'].append('identity'); m['optional_permissions'].remove('identity'); json.dump(m, open(pkg + '/manifest.json', 'w'))
checks = failures = 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
class Browser:
    def __init__(self, name):
        self.name = name; self.dir = tempfile.mkdtemp(dir=temp); self.c = c = CDP(self.dir); self.ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; self.sw = c.worker(self.ext); c.vouch = True; now = int(time.time() * 1000)
        c.ev(self.sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps({'items': {}, 'courses': [{'id': '77001', 'name': 'Biology', 'section': '1'}], 'origin': 'https://demo.schoology.com', 'nx:scope': 'demo.schoology.com|4242', 'lastSync': {'at': now, 'status': 'done', 'mode': 'quick', 'new': 0, 'changed': 0, 'unchanged': 0}, 'autoAt': now,
            'nx:google': 'http://localhost:%d' % PORT, 'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': 'system'}}))
        self.s = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % self.ext})['targetId']); c.send('Page.enable', session=self.s); c.send('Emulation.setFocusEmulationEnabled', {'enabled': True}, self.s)
        self.until("!!document.querySelector('.nx .main,.nx .page')"); self.js("window.confirm=()=>true;chrome.permissions.request=async()=>true;0")
    def js(self, x): return self.c.ev(self.s, x)
    def until(self, js, limit=15):
        end = time.time() + limit
        while time.time() < end:
            try:
                if self.js('!!(%s)' % js): return True
            except RuntimeError: pass
            time.sleep(.1)
        return False
    def devices(self): self.js("location.hash='#settings?{\"tab\":\"devices\"}';0"); time.sleep(.3)
    def press(self, text, limit=10):
        find = "[...document.querySelectorAll('.nx button')].find((x)=>x.offsetParent&&!x.disabled&&x.textContent.trim()===%s)" % json.dumps(text)
        return self.until(find, limit) and self.js("(()=>{const b=%s;b.focus();b.click();return true})()" % find)
    def has(self, text, limit=15): return self.until("document.body.innerText.includes(%s)" % json.dumps(text), limit)
    def choose(self, text): return self.until("[...document.querySelectorAll('.nx label')].find((x)=>x.textContent.startsWith(%s))" % json.dumps(text)) and self.js("([...document.querySelectorAll('.nx label')].find((x)=>x.textContent.startsWith(%s)).querySelector('input').click(),1)" % json.dumps(text))
    def shot(self, name):
        if OUT: time.sleep(.5); self.c.shot(self.s, os.path.join(OUT, 'drive-%s-%s.png' % (name, self.name)))
    def tell(self, **m): return self.js('chrome.runtime.sendMessage(%s)' % json.dumps(m))
    def task(self, id, title): return self.js("chrome.runtime.sendMessage({type:'nxOp',name:'setTask',args:{id:%s,patch:{title:%s,date:'2027-01-12'}}})" % (json.dumps(id), json.dumps(title)))
    def titles(self): return self.js("chrome.storage.local.get(null).then((r)=>Object.entries(r).filter(([k])=>k.startsWith('nx:data:')).flatMap(([,d])=>Object.values(d.tasks||{}).map((t)=>t.title)).sort())")
    def got(self, title):
        for _ in range(20):
            self.tell(type='nxAccount', action='now')
            if title in self.titles(): return True
            time.sleep(.3)
        return False
google = subprocess.Popen(['node', 'test/google.mjs', str(PORT)], cwd=ROOT + '/../Cloud', stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True); a = b = None
try:
    google.stdout.readline(); a = Browser('a'); b = Browser('b')
    for x in (a, b): x.devices()
    check('this browser alone is the first choice, and chosen', a.until("document.querySelector('.nx input[name=nxway]:checked')?.closest('label').textContent.startsWith('Only this browser')")); a.shot('choice')
    a.choose('Google Drive'); check('what Nexus can see is said before signing in', a.has('It can’t see your files')); a.shot('google')
    check('signing in with Google', a.press('Sign in with Google')); check('the recovery code is shown once', a.until("document.querySelector('.modal .bigcode')")); a.shot('code')
    code = a.js("document.querySelector('.modal .bigcode')?.textContent"); a.js("document.querySelector('.modal input[type=checkbox]').click()"); a.press('Done'); check('this browser is the first', a.has('This browser'))
    check('the code is nowhere in this browser', a.js("chrome.storage.local.get(null).then((r)=>JSON.stringify(r).includes(%s))" % json.dumps(code)), False)
    a.task('tatlas', 'Bring the atlas'); a.tell(type='nxAccount', action='now'); a.shot('first')
    b.choose('Google Drive'); b.press('Sign in with Google'); check('the second finds the first', b.has('You already sync through this Google Drive')); b.shot('waiting')
    # The question comes wherever the student is in Nexus, not only in its settings.
    a.js("location.hash='#home';0"); check('the first is asked, on any page', a.has('Is this you?', 25)); D = "document.querySelector('.bigcode.digits')"; check('digits on both', a.until(D) and b.until(D)); da, db = a.js(D + '.textContent'), b.js(D + '.textContent'); check('the same six', [da == db, len(da.replace(' ', ''))], [True, 6]); a.shot('asked'); b.shot('digits')
    b.press('Yes, it’s the same'); time.sleep(3); check('signing in and its own yes are not enough', b.has('Last here', 1), False); a.press('Yes, let it in'); check('let in from the other one', b.has('Last here', 20)); check('it is said there', a.has('can now sync with your devices')); check('the question is gone', a.has('Is this you?', 1), False); a.devices(); check('which account is which', b.has('Which account is which')); check('and has the work', b.got('Bring the atlas')); b.shot('in')
    b.task('tlab', 'Lab notes'); b.tell(type='nxAccount', action='now'); check('work goes the other way', a.got('Lab notes')); a.devices(); a.shot('two')
    check('the browser that is lost is removed', a.press('Remove')); time.sleep(1); b.tell(type='nxAccount', action='now'); b.js('location.reload()'); time.sleep(1); b.until("!!document.querySelector('.nx .main,.nx .page')"); b.js("window.confirm=()=>true;chrome.permissions.request=async()=>true;0"); b.devices()
    check('a removal shows a new recovery code', a.until("!!document.querySelector('.modal .bigcode')")); fresh = a.js("document.querySelector('.modal .bigcode')?.textContent"); a.js("document.querySelector('.modal input[type=checkbox]').click()"); a.press('Done')
    check('it is told, and keeps its work', [b.has('was removed from your devices'), b.titles()], [True, ['Bring the atlas', 'Lab notes']]); b.shot('removed')
    a.task('tafter', 'After the loss'); a.tell(type='nxAccount', action='now')
    b.choose('Google Drive'); b.press('Sign in with Google'); b.press('I don’t have another device'); b.until("document.querySelector('.nx textarea')"); b.js("(()=>{const i=document.querySelector('.nx textarea');i.value=%s;i.dispatchEvent(new Event('input',{bubbles:true}))})()" % json.dumps(code)); b.shot('recover')
    b.press('Use this code'); check('the old recovery code opens nothing any more', b.has('does not belong to the devices', 20)); b.js("(()=>{const t=document.querySelector('textarea.linkcode');t.value=%s;t.dispatchEvent(new Event('input'))})()" % json.dumps(fresh))
    b.press('Use this code'); check('the new recovery code lets it in again', b.has('Last here', 20)); check('with everything since', b.got('After the loss'))
    check('nobody is signed in to Google through Nexus’s settings', a.js("chrome.storage.local.get(null).then((r)=>JSON.stringify(r).includes('access_token'))"), False)
    # Google Calendar: another sign-in, beside the school's calendar, and its own page on a click.
    import urllib.request, datetime as dt
    def say(what, *args): urllib.request.urlopen(urllib.request.Request('http://localhost:%d/~do' % PORT, json.dumps({'what': what, 'args': args}).encode(), method='POST')).read()
    noon = dt.datetime.now().astimezone().replace(hour=12, minute=0, second=0, microsecond=0); at = lambda h: {'dateTime': (noon + dt.timedelta(hours=h)).isoformat()}
    say('calendar', 'team', {'summary': 'Team', 'selected': True, 'backgroundColor': '#0b8043'}); say('event', 'team', {'id': 'p', 'summary': 'Practice', 'start': at(4), 'end': at(5), 'htmlLink': 'https://calendar.google.com/x'}); say('event', '', {'id': 'd', 'summary': 'Dentist', 'start': at(1), 'end': at(2)})
    a.js("location.hash='#settings?{\"tab\":\"schedule\"}';0"); check('Google Calendar has a place of its own', a.press('Show my Google Calendar')); check('its calendars can be chosen', a.until("[...document.querySelectorAll('[data-nx-google-days] label')].some((x)=>x.textContent.includes('Team'))")); a.js("document.querySelector('[data-nx-google-days]').scrollIntoView()"); a.shot('calendars')
    check('schoolwork goes into a calendar of its own there', a.press('Add my schoolwork to Google Calendar') and a.until("document.querySelector('[data-nx-google-put] details')")); a.js("document.querySelector('[data-nx-google-put]').scrollIntoView()"); a.shot('put')
    check('and it says nothing is wrong', a.js("!!document.querySelector('[data-nx-google-put] .notice')"), False)
    a.js("location.hash='#calendar?{\"view\":\"week\"}';0"); check('its events are beside the school day', a.has('Practice') and a.has('Dentist')); a.shot('week')
    a.js("window.open=(u)=>{window.__opened=u};[...document.querySelectorAll('.nx [data-event]')].find((x)=>x.textContent.includes('Practice')).click()"); check('a click opens it at Google, never the editor', [a.js('window.__opened'), a.js("!!document.querySelector('.nx [role=dialog]')")], ['https://calendar.google.com/x', False])
except Exception as e:
    failures += 1; print('FAIL stopped: %r' % e, flush=True)
finally:
    for x in (a, b):
        if x and failures: x.shot('stopped'); print(x.name, '|', (x.js('document.body.innerText') or '')[-700:].replace('\n', ' / '))
        if x: x.c.close()
    google.terminate(); google.wait(); shutil.rmtree(temp, ignore_errors=True)
print('%d checks, %d failed' % (checks, failures)); sys.exit(1 if failures else 0)
