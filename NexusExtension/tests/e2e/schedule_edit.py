#!/usr/bin/env python3
"""Setting up a timetable by hand in Settings, in a real Chrome with real keys: nothing entered is undone by the next thing entered,
one day's times go to every day while the periods carry on, and the times say which class is in each period. Invented school.
Usage: tests/e2e/schedule_edit.py [extension folder] [folder for pictures]"""
import json, os, shutil, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE]
from cdp import CDP
SRC = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else '.'); OUT = sys.argv[2] if len(sys.argv) > 2 else ''
pkg = os.path.join(tempfile.mkdtemp(), 'x'); shutil.copytree(SRC, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
checks = failures = 0
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': pkg})['id']; sw = c.worker(ext); now = int(time.time() * 1000)
    SCOPE = 'test.schoology.com|12345'; KEY = 'nx:cal:' + SCOPE
    c.ev(sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps({'nx:scope': SCOPE, 'nx:idHosts': {'test.schoology.com': 1}, 'origin': 'https://test.schoology.com', 'courses': [], 'items': {}, 'lastSync': {'at': now, 'status': 'done', 'mode': 'quick'},
        'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': now}, 'mode': 'redesigned', 'themeId': 'nexus-light'}}))
    s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s)
    c.send('Emulation.setDeviceMetricsOverride', {'width': 1280, 'height': 1000, 'deviceScaleFactor': 1, 'mobile': False}, s)
    c.send('Page.navigate', {'url': 'chrome-extension://%s/src/app/app.html' % ext}, s); time.sleep(1.5)
    made = c.ev(s, "(async()=>{const t=NexusTimetable.starter({kind:'rotation',name:'Year',start:'2026-08-25',end:'2027-06-09',periods:7,rotationLength:3,firstStart:490,periodMinutes:60});const r=await chrome.runtime.sendMessage({type:'nxCal',op:'saveTimetable',args:{timetable:t}});return r.ok})()")
    check('a rotation of three days with seven periods', made)
    c.ev(s, "location.hash='#settings?'+encodeURIComponent(JSON.stringify({tab:'schedule'}));1"); c.send('Page.reload', session=s); time.sleep(1.5)
    DEEP = "const deep=(r,q)=>{const o=[...r.querySelectorAll(q)];for(const e of r.querySelectorAll('*'))if(e.shadowRoot)o.push(...deep(e.shadowRoot,q));return o};const all=(q)=>deep(document,q);"
    js = lambda body: c.ev(s, '(()=>{%s%s})()' % (DEEP, body))
    def until(body, limit=6):
        end = time.time() + limit
        while time.time() < end:
            if js(body): return True
            time.sleep(.05)
        return False
    if not until("return all('.perclass').length===7", 3):
        js("const b=all('button,a').find((x)=>/Settings/.test(x.textContent));b&&b.click()"); time.sleep(.6)
        js("const b=all('button').find((x)=>/chedule/.test(x.textContent));b&&b.click()")
    check('the schedule opens in Settings', until("return all('.perclass').length===7"))
    tt = lambda: list(json.loads(c.ev(sw, "chrome.storage.local.get(%s).then((r)=>JSON.stringify(r[%s].timetables))" % (json.dumps(KEY), json.dumps(KEY)))).values())[0]
    colours = lambda: {x['name']: x['colorHex'] for x in tt()['classes']}
    def field(i): js("const e=all('.perclass')[%d];e.focus();e.select()" % i)
    def typed(t): c.send('Input.insertText', {'text': t}, s)
    def key(k, code): [c.send('Input.dispatchKeyEvent', {'type': t, 'key': k, 'code': k, 'windowsVirtualKeyCode': code, **({'text': '\r'} if t == 'keyDown' else {})}, s) for t in ('keyDown', 'keyUp')]
    def colour(i, v): js("const e=all('.perrow')[%d].querySelector('input[type=color]');e.value='%s';e.dispatchEvent(new Event('change',{bubbles:true}))" % (i, v))
    field(0); typed('English'); key('Enter', 13); js("document.activeElement.blur();const a=all('.perclass')[0].getRootNode().activeElement;a&&a.blur()")
    check('a class is entered', until("return all('.perrow')[0].querySelector('input[type=color]')!==null"))
    # The colour window closes because the next box was clicked: its colour is chosen while the cursor is already there.
    field(1); colour(0, '#12ab34'); time.sleep(.6); typed('Math'); key('Enter', 13); time.sleep(.8)
    check('a colour stays when the next class is entered', colours().get('English'), '#12ab34'); check('and that class is there', 'Math' in colours())
    js("const a=all('.perclass')[0].getRootNode().activeElement;a&&a.blur()"); time.sleep(.5)
    field(0); typed('English 10'); key('Enter', 13); time.sleep(.6)
    check('a class given another name keeps its colour, and is still one class', (colours().get('English 10'), len(colours())), ('#12ab34', 2))
    js("const a=all('.perclass')[0].getRootNode().activeElement;a&&a.blur()"); time.sleep(.5)
    # Day 1: periods 6 and 7 go, lunch comes; then the same times everywhere.
    for n in (7, 6): js("all('button[aria-label=\"Remove Period %d\"]')[0].click()" % n); time.sleep(.5)
    js("all('button').find((b)=>b.textContent==='Add to this day').click()"); time.sleep(.6)
    js("window.confirm=(t)=>{window.__asked=t;return true};all('button').find((b)=>b.textContent==='Use these times on every day').click()"); time.sleep(.8)
    if not js("return !!window.__asked"): c.send('Page.handleJavaScriptDialog', {'accept': True}, s); time.sleep(.6)
    days = [[b.get('period') for b in sorted(d['blocks'], key=lambda b: b['startMinute']) if b['kind'] == 'classPeriod'] for d in tt()['templates']]
    check('the periods carry on from one day to the next', [''.join(d) for d in days], ['12345', '67123', '45671'])
    check('and every day has lunch and the same bells', len({json.dumps(sorted([b['kind'], b['startMinute'], b['endMinute']] for b in d['blocks'])) for d in tt()['templates']}), 1)
    check('the question said so first', js("return window.__asked||''"), 'Use Day 1’s times on every day? Periods will be:\nDay 2: 6 7 1 2 3\nDay 3: 4 5 6 7 1')
    js("all('button,[role=tab]').find((b)=>b.textContent.trim()==='Day 2').click()"); time.sleep(.4)
    names = "return all('.blkrow').map((r)=>{const e=r.querySelector('.blklabel');return e.tagName==='SELECT'?e.selectedOptions[0].textContent:e.value||e.textContent})"
    check('the times say which class is in each period', js(names), ['Period 6', 'Period 7', 'Period 1 · English 10', 'Period 2 · Math', 'Period 3', 'Lunch'])
    if OUT:
        js("all('.blklist')[0].scrollIntoView({block:'center'})"); time.sleep(.4); c.shot(s, os.path.join(OUT, 'schedule-times.png'))
        c.send('Emulation.setDeviceMetricsOverride', {'width': 390, 'height': 900, 'deviceScaleFactor': 1, 'mobile': False}, s); time.sleep(.5); js("all('.blklist')[0].scrollIntoView({block:'center'})"); time.sleep(.3); c.shot(s, os.path.join(OUT, 'schedule-times-narrow.png'))
        c.send('Emulation.setDeviceMetricsOverride', {'width': 1280, 'height': 1000, 'deviceScaleFactor': 1, 'mobile': False}, s); time.sleep(.3)
    js("const e=all('.blkrow')[0].querySelector('select');e.value='4';e.dispatchEvent(new Event('change',{bubbles:true}))"); time.sleep(.6)
    check('another period can be put in its place', (js(names)[0], [''.join(b['period'] for b in sorted(d['blocks'], key=lambda b: b['startMinute']) if b['kind'] == 'classPeriod') for d in tt()['templates']]), ('Period 4', ['12345', '47123', '45671']))
finally: c.close()
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
