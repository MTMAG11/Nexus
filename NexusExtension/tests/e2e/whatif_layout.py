"""Where the What-if inspector really is, measured in rendered pages (not in the DOM alone).
Usage: whatif_layout.py [outdir]   Loads tests/whatif-layout.html at several widths and nestings and checks geometry:
the inspector is displayed, in its own column to the right of the report, inside the viewport, not overlapping,
and (always on) the inspector holds every course grade from the start. Screenshots go to outdir when given."""
import json, os, sys, tempfile, time
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP
HERE = os.path.dirname(os.path.abspath(__file__)); PAGE = 'file://' + os.path.abspath(os.path.join(HERE, '..', 'whatif-layout.html'))
OUT = next((a for a in sys.argv[1:] if a != '.'), '')      # '.' is what all.sh gives every script first; pictures never go into the extension's own folder
if OUT: os.makedirs(OUT, exist_ok=True)
fails = 0
def check(name, ok, detail=''):
    global fails
    if not ok: fails += 1
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)
MEASURE = """(()=>{const r=(e)=>{if(!e)return null;const b=e.getBoundingClientRect();const cs=getComputedStyle(e);return {x:Math.round(b.left),y:Math.round(b.top),w:Math.round(b.width),h:Math.round(b.height),display:cs.display,vis:cs.visibility,pos:cs.position}};
 const aside=document.querySelector('[data-nx-wi=inspector]');const course=document.querySelector('.gradebook-course');
 const cs=[...document.querySelectorAll('.gradebook-course')].map(r);
 let covered=null;if(aside){const b=aside.getBoundingClientRect();const el=document.elementFromPoint(Math.min(innerWidth-2,b.left+b.width/2),Math.min(innerHeight-2,Math.max(2,b.top+20)));covered=!!el&&!aside.contains(el)&&el!==aside;}
 return {vw:innerWidth,sw:document.documentElement.scrollWidth,aside:r(aside),hidden:aside?aside.hidden:null,course:r(course),courses:cs,covered,
  outs:document.querySelectorAll('.nx-wi-out').length,fields:document.querySelectorAll('.nx-wi-edit').length,layout:(document.querySelector('[data-nx-wi-layout]')||{getAttribute:()=>null}).getAttribute('data-nx-wi-layout'),
  bar:r(document.querySelector('[data-nx-wi=bar]')),idle:aside?aside.querySelectorAll('.nx-wi-idle').length:0,tog:document.querySelectorAll('.nx-wi-tog').length,posted:[...document.querySelectorAll('.nx-wi-edit input[type=text]')].filter(i=>i.value!=='').length}})()"""
c = CDP(tempfile.mkdtemp(), extra=('--allow-file-access-from-files',))
def load(q, w, h=900, shot=''):
    t = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; s = c.attach(t)
    c.send('Page.enable', session=s); c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': h, 'deviceScaleFactor': 1, 'mobile': False}, s)
    c.send('Page.navigate', {'url': PAGE + '?' + q}, s)
    for _ in range(60):
        time.sleep(0.25)
        if 'ready' in (c.ev(s, 'document.title') or ''): break
    time.sleep(0.4)
    m = c.ev(s, 'JSON.stringify(' + MEASURE + ')'); m = json.loads(m)
    if shot and OUT: c.shot(s, os.path.join(OUT, shot + '.png'))
    c.send('Target.closeTarget', {'targetId': t}); return m
try:
    for v in ('a', 'b', 'c', 'd', 'e'):
        for w in (1280, 1440, 1920):
            tag = 'v%s-%d' % (v, w)
            off = load('v=%s' % v, w, shot=tag + '-off')
            check(tag + ' idle: always on, no toggle, fields hold the posted scores, panel lists the course grades', off['tog'] == 0 and off['fields'] > 5 and off['posted'] > 0 and off['idle'] >= 2, off)
            on = load('v=%s&on=1' % v, w, shot=tag + '-on')
            a, cse = on['aside'], on['course']
            vis = bool(a) and not on['hidden'] and a['display'] != 'none' and a['w'] >= 280 and a["h"] > 60
            check(tag + ' on: the inspector is displayed at once', vis, a)
            if vis:
                check(tag + ' on: it is inside the viewport', a['x'] >= 0 and a['x'] + a['w'] <= on['vw'] + 1, a)
                check(tag + ' on: its own column, right of the report, no overlap', all(cc['x'] + cc['w'] <= a['x'] + 1 for cc in on['courses']), [a, on['courses'][:1]])
                share = cse['w'] / float(cse['w'] + a['w'])
                check(tag + ' on: the report keeps roughly 70-78% of the workspace', 0.68 <= share <= 0.8, (cse['w'], a['w']))
                check(tag + ' on: the report uses the width (no wide empty margins)', cse['x'] <= 40 and (cse['w'] + a['w']) >= on['vw'] * 0.88, (cse, a, on['vw']))
                check(tag + ' on: not covered by another element', on['covered'] is False, on['covered'])
            check(tag + ' on: no horizontal page scroll', on['sw'] <= on['vw'] + 1, (on['sw'], on['vw']))
            mod = load('v=%s&on=1&edit=3' % v, w, shot=tag + '-changed')
            check(tag + ' changed: results are in the inspector, none repeated under the grades', mod['outs'] == 0, mod['outs'])
    # narrow windows: stacked, with an explicit control that opens the panel
    for w in (900, 600):
        n = load('v=b&on=1&edit=2', w, shot='narrow-%d-on' % w)
        check('narrow %d: the report is not squeezed beside a panel' % w, n['aside'] is not None and all(cc['x'] + cc['w'] <= n['vw'] + 1 for cc in n['courses']) and n['sw'] <= n['vw'] + 1, n)
    t = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; s = c.attach(t)
    c.send('Page.enable', session=s); c.send('Emulation.setDeviceMetricsOverride', {'width': 900, 'height': 800, 'deviceScaleFactor': 1, 'mobile': False}, s)
    c.send('Page.navigate', {'url': PAGE + '?v=b&on=1&edit=2'}, s)
    for _ in range(60):
        time.sleep(0.25)
        if 'ready' in (c.ev(s, 'document.title') or ''): break
    time.sleep(0.4)
    st = json.loads(c.ev(s, "JSON.stringify((()=>{const o=document.querySelector('.nx-wi-open');const a=document.querySelector('[data-nx-wi=inspector]');return {shown:!!o&&getComputedStyle(o).display!=='none'&&!o.hidden,text:o&&o.textContent,bodyHidden:getComputedStyle(a.querySelector('.nx-wi-body')).display==='none'}})())"))
    check('narrow: a visible control opens the panel, which starts closed', st['shown'] and st['bodyHidden'], st)
    c.ev(s, "document.querySelector('.nx-wi-open').click()"); time.sleep(0.3)
    st2 = json.loads(c.ev(s, "JSON.stringify({bodyHidden:getComputedStyle(document.querySelector('[data-nx-wi=inspector] .nx-wi-body')).display==='none',text:document.querySelector('.nx-wi-open').textContent})"))
    check('narrow: pressing it shows the results', st2['bodyHidden'] is False, st2)
    if OUT: c.shot(s, os.path.join(OUT, 'narrow-900-open.png'))
    # a dark page
    for w in (1280, 1920):
        d = load('v=a&on=1&edit=3&theme=dark', w, shot='dark-%d-changed' % w)
        check('dark %d: inspector displayed beside the report' % w, d['aside'] is not None and d['aside']['w'] >= 280 and all(cc['x'] + cc['w'] <= d['aside']['x'] + 1 for cc in d['courses']), d['aside'])
    # the real-sized comparison: scrolling keeps the inspector in view (sticky)
    t2 = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; s2 = c.attach(t2)
    c.send('Page.enable', session=s2); c.send('Emulation.setDeviceMetricsOverride', {'width': 1440, 'height': 800, 'deviceScaleFactor': 1, 'mobile': False}, s2)
    c.send('Page.navigate', {'url': PAGE + '?v=b&on=1&edit=3'}, s2)
    for _ in range(60):
        time.sleep(0.25)
        if 'ready' in (c.ev(s2, 'document.title') or ''): break
    c.ev(s2, 'window.scrollTo(0, 500)'); time.sleep(0.4)
    top = c.ev(s2, "Math.round(document.querySelector('[data-nx-wi=inspector]').getBoundingClientRect().top)")
    check('scrolling: the inspector stays in view', 0 <= top <= 40, top)
    if OUT: c.shot(s2, os.path.join(OUT, 'scrolled-1440.png'))
finally:
    c.close()
print('RESULT: %d failures' % fails)
sys.exit(1 if fails else 0)
