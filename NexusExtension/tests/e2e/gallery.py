#!/usr/bin/env python3
"""Pictures play when they can be seen, and only then: in the cover picker, the quick panel, the library and on course cards.
Also: choosing keeps the place, a redraw is not noticed, dialogs stay inside the window. Invented data, a real Chrome.
Usage: tests/e2e/gallery.py [.] [folder for pictures]"""
import http.server, os, sys, tempfile, threading, time
from concurrent.futures import ThreadPoolExecutor
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE)); sys.path.insert(0, HERE)
from cdp import CDP
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=ROOT)
    def log_message(self, *a): pass
    def copyfile(self, a, b):
        try: super().copyfile(a, b)
        except OSError: pass      # the page went away first
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
JS = """const w=globalThis.__nexusRoots?.['nexus-ext-workspace'],rail=()=>globalThis.__nexusRoots?.['nexus-ext-rail'],wait=(n)=>new Promise((r)=>setTimeout(r,n)),
 by=(r,t)=>[...r.querySelectorAll('button')].find((b)=>b.textContent.trim().startsWith(t)),plays=(i)=>{if(i.dataset.live)return NexusStage.shows(i);const s=i.getAttribute('src')||'';return s.endsWith('.gif')||(s.endsWith('.avif')&&!s.endsWith('-still.avif'))},
 inside=(i,g)=>{const a=i.getBoundingClientRect(),b=g?g.getBoundingClientRect():{top:0,bottom:innerHeight};return a.height>0&&a.bottom>b.top+4&&a.top<b.bottom-4},far=(i,g)=>{const a=i.getBoundingClientRect(),b=g?g.getBoundingClientRect():{top:0,bottom:innerHeight};return a.top>b.bottom+4||a.bottom<b.top-4},
 set=async(p)=>{const v=(await chrome.storage.local.get('nx:settings'))['nx:settings'];await chrome.storage.local.set({'nx:settings':{...v,...p}});await wait(500)},spill=(m)=>{const b=m.getBoundingClientRect();return b.left<-1||b.right>innerWidth+1||b.top<-1||b.bottom>innerHeight+1||[...m.querySelectorAll(':scope>*,.cside>*,.lbar,.lgrid')].some((e)=>{const r=e.getBoundingClientRect();return r.width&&(r.left<b.left-1||r.right>b.right+1)})};"""
checks, failures = 0, 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
c = CDP(tempfile.mkdtemp()); OUT = sys.argv[-1] if len(sys.argv) > 1 else None
def page(url='theme=nexus-light&view=home', w=1280, h=800, less=False):
    s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s)
    c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': h, 'deviceScaleFactor': 1, 'mobile': False}, session=s)
    if less: c.send('Emulation.setEmulatedMedia', {'features': [{'name': 'prefers-reduced-motion', 'value': 'reduce'}]}, session=s)
    c.send('Page.navigate', {'url': 'http://127.0.0.1:%d/tests/visual.html?store=1&cal=1&grades=1&mode=redesigned&%s' % (srv.server_port, url)}, session=s)
    for _ in range(80):
        time.sleep(.1)
        try:
            if c.ev(s, "!!globalThis.__nexusRoots?.['nexus-ext-workspace']?.querySelector('main h1')&&!!globalThis.__nexusRoots?.['nexus-ext-rail']?.querySelector('button')"): break
        except RuntimeError: pass
    time.sleep(.4); return s
run = lambda s, body: c.ev(s, '(async()=>{' + JS + body + '})()')
try:
    s = page()
    check('the picker fits its window and opens straight on the pictures', run(s, "w.querySelector('.photobtn').click();await wait(900);const m=w.querySelector('.covermodal');return [spill(m),w.querySelectorAll('.coveredit .medpick').length>=30]"), [False, True])
    G = "const g=()=>w.querySelector('.coveredit .lgrid'),pics=()=>[...g().querySelectorAll('.medpick :is(img,canvas)')];"
    check('every picture in sight plays, the ones below are held', run(s, G + "const i=pics().filter((x)=>inside(x,g())),o=pics().filter((x)=>far(x,g()));return [i.length>5,i.every(plays),o.length>5,o.some(plays)]"), [True, True, True, False])
    check('only what is near is loaded, and scrolling brings all the rest', run(s, G + "await wait(700);const n=pics().length;for(let i=0;i<14;i++){g().scrollTop=g().scrollHeight;await wait(150)}const all=pics().length;const last=g().querySelector('.lmore');g().scrollTop=0;await wait(300);return [n>=30&&n<=90,all,!last]"), [True, 153 + 56, True])
    check('scrolled away it is a still again, and what came into sight plays', run(s, G + "const a=pics()[0];g().scrollTop=700;await wait(500);return [plays(a),pics().filter((x)=>inside(x,g())).every(plays)]"), [False, True])
    check('choosing keeps the place, marks the picture and plays it in the preview', run(s, G + "const p=pics().filter((x)=>inside(x,g()))[4],at=g().scrollTop;p.closest('button').click();await wait(400);const v=w.querySelector('.cpreview .cimg :is(img,canvas)');globalThis.kept=p;return [Math.abs(g().scrollTop-at)<2,p.isConnected,p.closest('button').getAttribute('aria-pressed'),plays(v),v.dataset.live?v.width>20:v.naturalWidth>0,v.dataset.live?v.dataset.live===p.dataset.live:v.src.split('/').pop()===p.src.split('/').pop().replace('-card','')]"), [True, True, 'true', True, True, True])
    check('a redraw from outside keeps the place and the same moving pictures', run(s, G + "const at=g().scrollTop;await chrome.storage.local.set({'nx:settings':{...(await chrome.storage.local.get('nx:settings'))['nx:settings'],nav:{layout:'compact'}}});await wait(700);return [Math.abs(g().scrollTop-at)<2,globalThis.kept.isConnected,plays(globalThis.kept)]"), [True, True, True])
    check('nothing plays while the page is hidden, and it goes on afterwards', run(s, G + "let hid=true;Object.defineProperty(document,'hidden',{configurable:true,get:()=>hid});document.dispatchEvent(new Event('visibilitychange'));const a=pics().some(plays);hid=false;document.dispatchEvent(new Event('visibilitychange'));const b=pics().filter((x)=>inside(x,g())).every(plays);delete document.hidden;return [a,b]"), [False, True])
    check('"Never" holds everything, the preview too', run(s, G + "await set({images:{animate:'never'}});return [pics().some(plays),plays(w.querySelector('.cpreview .cimg :is(img,canvas)'))]"), [False, False])
    s = page('theme=popup&view=home'); moves = "const cv=w.querySelector('.ccard canvas[data-live]'),pic=()=>cv.toDataURL();await wait(500);const a=pic();await wait(700);const b=pic();"
    check('a living cover really moves, stops with the pause button and goes on again', run(s, moves + "w.querySelector('.headacts [aria-label*=ause]').click();await wait(600);const c2=()=>w.querySelector('.ccard canvas[data-live]').toDataURL(),x=c2();await wait(700);const y=c2();w.querySelector('.headacts [aria-label*=lay]').click();await wait(600);const p=c2();await wait(700);return [a!==b,x===y,p!==c2()]"), [True, True, True])
    s = page('theme=popup&view=home', less=True); check('and is still for a system that asks for less motion', run(s, moves + 'return a===b'))
    s = page(less=True)
    check('a system that asks for less motion gets stills', run(s, "w.querySelector('.photobtn').click();await wait(900);return [...w.querySelectorAll('.coveredit .medpick :is(img,canvas)')].some(plays)"), False)
    s = page()
    check('Customize opens Studio with the themes, the worn one marked, a theme tried at once and Undo takes it back', run(s, "by(rail(),'Customize').click();await wait(1200);const m=()=>w.querySelector('.mk'),b=m().getBoundingClientRect(),tiles=()=>[...m().querySelectorAll('.mkpick')],now=()=>{const d=document.createElement('i');d.style.color=getComputedStyle(w.querySelector('.stg>.nx')).getPropertyValue('--nx-bg');document.body.append(d);const c=getComputedStyle(d).color;d.remove();return c},was=now(),n=tiles().length,on=tiles().filter((x)=>x.getAttribute('aria-pressed')==='true').length;tiles().find((x)=>x.getAttribute('aria-label')==='Observatory').click();await wait(500);const tried=now()!==was;m().querySelector('[aria-label=Undo]').click();await wait(500);const back=now()===was;by(m(),'Cancel').click();await wait(500);return [n>=20,on,b.right<=innerWidth+1&&b.bottom<=innerHeight+1,!!w.querySelector('main h1'),tried,back,!m()]"), [True, 1, True, True, True, True, True])
    check('the library plays the artwork in sight', run(s, "location.hash='#nexus/settings?'+encodeURIComponent(JSON.stringify({tab:'appearance'}));await wait(500);by(w,'Artwork').click();await wait(900);const im=[...w.querySelectorAll('.applib .medpick :is(img,canvas)')];return [im.filter((x)=>inside(x)).length>5,im.filter((x)=>inside(x)).every(plays),im.filter((x)=>x.getBoundingClientRect().top>innerHeight+300).some(plays)]"), [True, True, False])
    CARDS = "location.hash='#nexus/home';await wait(400);const cv=()=>[...w.querySelectorAll('.ccard .cover')],mv=(e)=>/\\.gif|(?<!-still)\\.avif/.test(e.style.backgroundImage)||[...e.querySelectorAll('img,canvas[data-live]')].some(plays);"
    check('asked to, course cards are still until pointed at', run(s, "await set({images:{animate:'hover'}});" + CARDS + "const a=cv().some(mv),k=cv()[0].closest('.ccard');k.dispatchEvent(new PointerEvent('pointerenter'));const b=mv(k.querySelector('.cover'));k.dispatchEvent(new PointerEvent('pointerleave'));return [cv().length>3,a,b,mv(k.querySelector('.cover'))]"), [True, False, True, False])
    s = page(); check('course cards play by themselves while they are in sight', run(s, CARDS + "await wait(500);const i=cv().filter((x)=>inside(x));return [i.length>0,i.every(mv)]"), [True, True])
    check('"Always" plays the cards in sight and not the ones below', run(s, "await set({images:{animate:'always'}});" + CARDS + "await wait(400);const i=cv().filter((x)=>inside(x)),o=cv().filter((x)=>x.getBoundingClientRect().top>innerHeight+20);return [i.length>0,i.every(mv),o.some(mv)]"), [True, True, False])
    for w, h in ((1000, 620), (700, 860), (390, 780), (320, 568)):
        s = page(w=w, h=h)
        check('at %dx%d the picker fits, with room for pictures and Save in reach' % (w, h), run(s, "w.querySelector('.photobtn').click();await wait(500);w.querySelectorAll('.medpick')[1].click();await wait(300);const m=w.querySelector('.covermodal'),b=by(m,'Save').getBoundingClientRect();return [spill(m),w.querySelector('.coveredit .lgrid').clientHeight>=%d,b.bottom<=innerHeight&&b.right<=innerWidth]" % (150 if h > 600 else 100)), [False, True, True])
        if OUT: c.shot(s, os.path.join(OUT, 'picker-%d.png' % w))
finally: c.close(); srv.shutdown()
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
