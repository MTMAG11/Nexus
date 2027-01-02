#!/usr/bin/env python3
"""Community from a student's theme to the owner's decision: `make community` with a database of its own, Nexus's screens in one tab, the dashboard with a passkey in another.
Needs `npm ci` in Cloud/ and the ports 8787, 8788 and 8091. Usage: tests/e2e/community.py [folder for pictures]"""
import json, os, shutil, subprocess, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE]
from cdp import CDP
OUT = sys.argv[1] if len(sys.argv) > 1 else ''; data = tempfile.mkdtemp(); checks = failures = 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
srv = subprocess.Popen(['node', 'community.mjs'], cwd=HERE + '/../../../Cloud', stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env={**os.environ, 'NEXUS_COMMUNITY_DATA': data + '/db'})
class Tab:
    def __init__(self, c, url, w=1440, h=900): self.c = c; self.s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=self.s); c.send('Emulation.setFocusEmulationEnabled', {'enabled': True}, self.s); c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': h, 'deviceScaleFactor': 1, 'mobile': False}, self.s); self.go(url)
    def go(self, url): self.c.send('Page.navigate', {'url': url}, session=self.s); time.sleep(.6)
    def js(self, x): return self.c.ev(self.s, x)
    def until(self, x, limit=12):
        end = time.time() + limit
        while time.time() < end:
            try:
                if self.js('!!(%s)' % x): return True
            except RuntimeError: pass
            time.sleep(.1)
        return False
    def has(self, t, limit=12): return self.until('document.body.innerText.includes(%s)' % json.dumps(t), limit)
    def press(self, t, where='body', n=0): return self.until("(()=>{const b=[...document.querySelectorAll('%s button')].filter((x)=>x.offsetParent&&!x.disabled&&x.textContent.trim()===%s)[%d];if(!b)return false;b.focus();b.click();return true})()" % (where, json.dumps(t), n), 6)
    def put(self, sel, text): return self.js("(()=>{const i=document.querySelector(%s);if(!i)return false;i.value=%s;for(const e of ['input','change'])i.dispatchEvent(new Event(e,{bubbles:true}));return true})()" % (json.dumps(sel), json.dumps(text)))
    def card(self, title, then): return self.js("(()=>{const c=[...document.querySelectorAll('article.card')].find((x)=>x.querySelector('h2')?.textContent===%s);if(!c)return null;%s})()" % (json.dumps(title), then))
    def shot(self, name):
        if OUT: time.sleep(.7); self.c.shot(self.s, os.path.join(OUT, 'community-%s.png' % name))
c = a = o = None
try:
    for line in srv.stdout:
        if 'Dashboard' in line: break
    c = CDP(tempfile.mkdtemp()); a = Tab(c, 'http://localhost:8091/')
    a.until("document.querySelector('.nx .main,.nx .page')"); a.js("window.confirm=()=>true;0"); a.press('Customize'); a.press('Community'); check('the shelf opens with what was picked', a.until("document.querySelectorAll('.mkcard').length>8") and a.has('Picked by Nexus')); a.shot('studio')
    names = a.js("[...document.querySelectorAll('.mkcard p b')].map((x)=>x.textContent)"); check('nothing stands there twice', len(names), len(set(names)))
    a.js("(()=>{const s=document.querySelector('select[aria-label=Style]');s.value='cozy';s.dispatchEvent(new Event('change'))})()"); check('a style narrows it down', a.until("[...document.querySelectorAll('.mkcard p b')].map((x)=>x.textContent).sort().join()==='Library lamp,Oat milk'"))
    a.js("[...document.querySelectorAll('.mkcard')].find((x)=>x.textContent.includes('Library lamp')).querySelector('.mkpick').click()"); a.press('See it on my page', '.modal'); check('tried on, nothing is saved yet', a.js("chrome.storage.local.get('nx:settings').then((r)=>r['nx:settings'].customThemes.length)"), 0); a.shot('tried'); a.press('Cancel')
    time.sleep(.5); check('and gone again without Done', a.js("chrome.storage.local.get('nx:settings').then((r)=>[r['nx:settings'].customThemes.length,r['nx:settings'].themeId])"), [0, 'hanami'])
    a.press('Customize'); a.press('Community'); a.until("document.querySelector('.mkcard')"); a.js("[...document.querySelectorAll('.mkcard')].find((x)=>x.textContent.includes('Oat milk')).querySelector('.mkpick').click()"); a.press('Use this theme', '.modal'); check('taken, it is one of your own and says where it is from', a.until("chrome.storage.local.get('nx:settings').then((r)=>{window.__t=r['nx:settings'].customThemes[0]})&&window.__t?.name==='Oat milk'&&/^nexus:/.test(__t.about.source)&&__t.about.by==='Biscuit'"))
    # Changed a little and sent in.
    a.js("(async()=>{const s=(await chrome.storage.local.get('nx:settings'))['nx:settings'],t=JSON.parse(JSON.stringify(s.customThemes[0]));t.id='theme-mine';t.name='Oat milk at night';t.base='dark';Object.assign(t.colors,{bg:'#1b1612',surface:'#26201a',sidebar:'#14100d',text:'#f4eadd',sidebarText:'#f4eadd',textMuted:'#c3b5a4',accent:'#e0a468'});await chrome.runtime.sendMessage({type:'nxSettings',patch:{customThemes:[...s.customThemes,t],themeId:t.id}})})()"); time.sleep(.8)
    a.press('Cancel'); time.sleep(.5); a.press('Customize'); a.press('By Nexus'); a.js("document.querySelector('.mklook').click()"); check('it can be published', a.press('Publish')); check('with a word about what it was made from', a.has('It was made from “Oat milk” by Biscuit')); a.shot('publish')
    a.js("[...document.querySelectorAll('.svctags input')].find((x)=>x.value==='cozy').click();[...document.querySelectorAll('.modal .check input')].pop().click()"); a.js("(()=>{const l=[...document.querySelectorAll('.modal label')].find((x)=>x.textContent.startsWith('Your creator name')),i=l.querySelector('input')||document.getElementById(l.htmlFor);i.value='Nexus Official';i.dispatchEvent(new Event('input',{bubbles:true}))})()"); a.press('Send it in', '.modal'); check('not under a name that sounds official', a.has('sounds like somebody official'))
    a.js("(()=>{const l=[...document.querySelectorAll('.modal label')].find((x)=>x.textContent.startsWith('Your creator name')),i=l.querySelector('input')||document.getElementById(l.htmlFor);i.value='Juniper';i.dispatchEvent(new Event('input',{bubbles:true}))})()"); a.press('Send it in', '.modal'); check('sent in', a.until("!document.querySelector('.modal.svc')"))
    # ---- the owner
    o = Tab(c, 'about:blank'); c.send('WebAuthn.enable', session=o.s); c.send('WebAuthn.addVirtualAuthenticator', {'options': {'protocol': 'ctap2', 'transport': 'internal', 'hasResidentKey': True, 'hasUserVerification': True, 'isUserVerified': True, 'automaticPresenceSimulation': True}}, session=o.s)
    o.go('http://localhost:8788/#community'); o.until("document.querySelector('input[type=password]')"); o.put('input[type=password]', 'only-on-this-computer'); o.press('Add a passkey'); check('the owner sees what waits', o.has('Oat milk at night')); o.shot('review')
    check('with its hints: a brand, hard to read, where it is from', [o.card(t, "return c.querySelector('.hints')?.innerText||''") is not None and w in (o.card(t, "return c.querySelector('.hints')?.innerText||''") or '') for t, w in (('Pokemon sunrise', 'pokemon'), ('Very quiet grey', 'read'), ('Oat milk at night', 'Made from'), ('Lakeside Example High', 'here already'))], [True] * 4)
    o.card('Pokemon sunrise', "const i=c.querySelector('input[list]');i.value='The name uses a brand. Give it a name of its own.';[...c.querySelectorAll('button')].find((b)=>b.textContent.startsWith('Don')).click();return 1"); check('refused with a reason', o.until("![...document.querySelectorAll('article h2')].some((x)=>x.textContent==='Pokemon sunrise')"))
    o.card('Oat milk at night', "[...c.querySelectorAll('button')].find((b)=>b.textContent==='Publish').click();return 1"); check('and published', o.until("![...document.querySelectorAll('article h2')].some((x)=>x.textContent==='Oat milk at night')"))
    o.card('Lakeside Example High', "[...c.querySelectorAll('button')].find((b)=>b.textContent==='Publish in its place').click();return 1"); o.press('Replace it', 'dialog'); check('a better schedule takes the place of the old one', o.until("![...document.querySelectorAll('article h2')].some((x)=>x.textContent==='Lakeside Example High')"))
    o.js("location.hash='community?part=reports'"); check('reports, what is hidden first', o.until("document.querySelector('article h2')?.textContent==='Autumn bus stop'") and o.has('Show how to reach them') and not o.js("document.body.innerText.includes('somebody@example.com')")); o.press('Says it is theirs. Show how to reach them'); check('a way to reach somebody only when asked for', o.has('somebody@example.com')); o.press('Look at it'); o.shot('reports'); o.press('Nothing wrong, show it again'); check('put back', o.until("![...document.querySelectorAll('article h2')].some((x)=>x.textContent==='Autumn bus stop')"))
    o.js("location.hash='community?part=published'"); check('everything that is out', o.has('Arcade at night') and o.has('could you look again')); o.shot('published'); o.js("location.hash='community?part=creators'"); check('and who made it', o.has('Juniper') and o.has('Theme maker')); o.shot('creators')
    o.js("(()=>{const r=[...document.querySelectorAll('tr')].find((x)=>x.textContent.includes('Orbit')),s=r.querySelector('select');s.value='blocked';s.dispatchEvent(new Event('change'))})()"); o.press('Block', 'dialog'); time.sleep(1); shelf = json.loads(o.c.ev(a.s, "fetch('http://localhost:8787/v1/themes?sort=new').then((r)=>r.text())")); check('blocked, nothing of theirs is out', [any(x['by'] == 'Orbit' for x in shelf['items']), any(x['theme']['name'] == 'Oat milk at night' and x['by'] == 'Juniper' for x in shelf['items'])], [False, True])
    check('the dashboard has no trouble of its own', o.js("document.body.innerText.includes('That did not work')"), False)
    # ---- back to the student
    a.press('Cancel'); a.js("location.hash='settings?'+encodeURIComponent(JSON.stringify({tab:'schedule'}))"); check('schools can be looked for', a.press('Find your school')); a.put('.modal input[type=search]', 'invented'); check('found once', a.until("document.querySelectorAll('.modal .list li').length===1")); a.press('Look at it', '.modal'); a.shot('school'); a.press('Use this schedule', '.modal'); time.sleep(.6)
    a.press('Share this one with your school'); check('what is shared says what stays', a.has('Your classes, rooms and teachers stay here')); a.shot('share-school'); a.press('Cancel', '.modal')
    # Changed again: offered as a newer version of the one that is out, and two windows that do it do not overwrite each other.
    a.press('Customize'); a.press('By Nexus'); a.js("document.querySelector('.mklook').click()"); a.press('Publish'); sel = "[...document.querySelectorAll('.modal select')].find((x)=>x.textContent.includes('A new version of'))"
    check('what is out already can be changed', a.until("(()=>{const s=%s;return s&&s.value&&s.selectedOptions[0].textContent.includes('Oat milk at night')})()" % sel)); check('with what was said about it', a.until("[...document.querySelectorAll('.svctags input')].filter((x)=>x.checked).map((x)=>x.value).join()==='cozy'")); a.shot('again')
    a.js("(async()=>{const s=(await chrome.storage.local.get('nx:settings'))['nx:settings'];window.__id=%s.value;return 1})()" % sel); a.js("[...document.querySelectorAll('.modal .check input')].pop().click()"); a.press('Send it in', '.modal'); check('sent in again, or told that nothing changed', a.until("!document.querySelector('.modal.svc')||/exactly like|Nothing changed/.test(document.querySelector('.modal.svc').innerText)"))
    a.press('Cancel', '.modal'); a.press('Cancel')
    a.js("location.hash='settings?'+encodeURIComponent(JSON.stringify({tab:'about'}))"); a.press('What you published'); check('the student sees what became of it', a.has('Out for everyone') and a.has('Theme maker')); a.shot('mine')
except Exception as e:
    failures += 1; print('FAIL stopped: %r' % e, flush=True)
    for t, n in ((a, 'a'), (o, 'o')):
        if t: t.shot('stopped-' + n); print(n, '|', (t.js('document.body.innerText') or '')[-700:].replace('\n', ' / '))
finally:
    if c: c.close()
    srv.terminate()
    try: srv.wait(8)
    except Exception: srv.kill()
    shutil.rmtree(data, ignore_errors=True)
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
