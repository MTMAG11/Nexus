#!/usr/bin/env python3
"""Setting up a timetable by hand in Settings, in a real Chrome with real keys: nothing entered is undone by the next thing entered,
one day's times go to every day while the periods carry on, and the times say which class is in each period. Invented school.
The last part is on Schoology's own home page: there Nexus lives in a shadow root, where an event forgets its field as soon as it is handled.
Usage: tests/e2e/schedule_edit.py [extension folder] [folder for pictures]"""
import json, os, shutil, sys, tempfile, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, '..', 'perf')]
import synth
from cdp import CDP
SRC = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else '.'); OUT = sys.argv[2] if len(sys.argv) > 2 else ''
pkg = os.path.join(tempfile.mkdtemp(), 'x'); shutil.copytree(SRC, pkg, ignore=shutil.ignore_patterns('build', 'tests', '__pycache__', 'CLAUDE.md', '.*'))
checks = failures = 0; srv = None
def check(name, got, want=True):
    global checks, failures
    checks += 1; ok = got == want; failures += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %r, want %r' % (got, want)), flush=True)
c = CDP(tempfile.mkdtemp()); c.vouch = True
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
    colors = lambda: {x['name']: x['colorHex'] for x in tt()['classes']}
    def field(i): js("const e=all('.perclass')[%d];e.focus();e.select()" % i)
    def typed(t): c.send('Input.insertText', {'text': t}, s)
    def key(k, code): [c.send('Input.dispatchKeyEvent', {'type': t, 'key': k, 'code': k, 'windowsVirtualKeyCode': code, **({'text': '\r'} if t == 'keyDown' else {})}, s) for t in ('keyDown', 'keyUp')]
    def color(i, v): js("const e=all('.perrow')[%d].querySelector('input[type=color]');e.value='%s';e.dispatchEvent(new Event('change',{bubbles:true}))" % (i, v))
    field(0); typed('English'); key('Enter', 13); js("document.activeElement.blur();const a=all('.perclass')[0].getRootNode().activeElement;a&&a.blur()")
    check('a class is entered', until("return all('.perrow')[0].querySelector('input[type=color]')!==null"))
    # The color window closes because the next box was clicked: its color is chosen while the cursor is already there.
    field(1); color(0, '#12ab34'); time.sleep(.6); typed('Math'); key('Enter', 13); time.sleep(.8)
    check('a color stays when the next class is entered', colors().get('English'), '#12ab34'); check('and that class is there', 'Math' in colors())
    js("const a=all('.perclass')[0].getRootNode().activeElement;a&&a.blur()"); time.sleep(.5)
    field(0); typed('English 10'); key('Enter', 13); time.sleep(.6)
    check('a class given another name keeps its color, and is still one class', (colors().get('English 10'), len(colors())), ('#12ab34', 2))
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
    # A lunch that begins too early says so, on its row and on the day's tab.
    pick = lambda sel, i, v: js("const e=all('%s')[%d];e.value='%s';e.dispatchEvent(new Event('change',{bubbles:true}))" % (sel, i, v))
    check('the end of a period says how long that makes it', js("return all('.blkrow')[0].querySelectorAll('select[data-time]')[1].selectedOptions[0].textContent.replace(/\\s/g,' ')"), '9:10 AM · 60 min')
    pick('.blkrow:last-child select[data-time]', 0, '800'); time.sleep(.6)
    check('two entries at the same time say so', js("return [all('.clash').map((x)=>x.textContent),all('[role=tab]').some((x)=>x.textContent==='Day 2 · overlap')]"), [['Overlaps Lunch by 10 min', 'Overlaps Period 3 by 10 min'], True])
    if OUT: js("all('.blklist')[0].scrollIntoView({block:'center'})"); time.sleep(.3); c.shot(s, os.path.join(OUT, 'schedule-overlap.png'))
    # Real courses: chosen from a list, linked, with their own color.
    c.ev(sw, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps({'courses': [{'id': '1010', 'name': 'English 9', 'listed': True}, {'id': '2020', 'name': 'Biology', 'listed': True}]}))
    check('with courses, a class is chosen from a list', until("return all('select.perclass').length===7"))
    check('the list has the courses, the names typed before, and typing', js("return [...all('select.perclass')[0].options].map((o)=>o.textContent)"), ['No class', 'Biology', 'English 9', 'English 10', 'Math', 'Type a name…'])
    pick('.perclass', 0, 'course:1010'); pick('.perclass', 2, 'course:2020'); time.sleep(.9)
    cal = json.loads(c.ev(sw, 'chrome.storage.local.get(%s).then((r)=>JSON.stringify(r[%s]))' % (json.dumps(KEY), json.dumps(KEY)))); t = list(cal['timetables'].values())[0]
    linked = {p['label']: cal['prefs']['links'].get((p.get('classID') or '').lower()) for p in t['periods']}
    check('two courses chosen in a row are both linked, and no class is left over', (linked['1'], linked['2'], linked['3'], sorted(x['name'] for x in t['classes'])), ('1010', None, '2020', ['Biology', 'English 9', 'Math']))
    js("const e=all('.perrow')[0].querySelector('input[type=color]');e.value='#0a7f5a';e.dispatchEvent(new Event('change',{bubbles:true}))"); time.sleep(.7)
    check('a color chosen here is the course\'s color', c.ev(sw, "chrome.storage.local.get(null).then((r)=>r['nx:data:%s'].courses['1010'].color)" % SCOPE), '#0a7f5a')
    # A school's own timetable over this one.
    js("window.confirm=()=>true;const e=all('select').find((x)=>[...x.options].some((o)=>o.value==='uprep-us'));e.value='uprep-us';e.dispatchEvent(new Event('change',{bubbles:true}))"); time.sleep(.9)
    check('a school fills in days and bells; the classes stay', js("return [all('.perlabel').map((x)=>x.textContent).pop(),all('.perclass').slice(0,3).map((x)=>x.selectedOptions[0].textContent),all('[role=tab]').map((x)=>x.textContent).filter((x)=>/Day|Intensive|overlap/.test(x))]"), ['Period 7', ['English 9', 'Math', 'Biology'], ['Day 1', 'Day 2', 'Day 3']])
    check('nothing on it overlaps', js("return all('.clash').length"), 0)
    if OUT:
        js("all('.perlist')[0].scrollIntoView({block:'start'})"); time.sleep(.3); c.shot(s, os.path.join(OUT, 'schedule-preset.png')); js("all('h1')[0].scrollIntoView()"); time.sleep(.3); c.shot(s, os.path.join(OUT, 'schedule-top.png'))
    js("all('button').find((b)=>b.textContent==='Add another schedule').click()"); time.sleep(.4); js("const e=all('select').find((x)=>[...x.options].some((o)=>o.value==='uprep-ms'));e.value='uprep-ms';e.dispatchEvent(new Event('change',{bubbles:true}))"); time.sleep(.4)
    if OUT: c.shot(s, os.path.join(OUT, 'schedule-setup.png'))
    js("all('button').find((b)=>b.textContent==='Create schedule').click()"); time.sleep(.9)
    made = json.loads(c.ev(sw, 'chrome.storage.local.get(%s).then((r)=>JSON.stringify(r[%s].timetables))' % (json.dumps(KEY), json.dumps(KEY))))
    check('a new schedule starts from a school in two steps', sorted(len(x['templates']) for x in made.values()), [3, 3])
    # Home and Calendar show a linked class as its course, by the name and color the student gave that course.
    c.ev(s, '''(async()=>{const S=(m)=>chrome.runtime.sendMessage(m),K=%s;const cal=(await chrome.storage.local.get(K))[K];for(const id of Object.keys(cal.timetables))await S({type:'nxCal',op:'removeTimetable',args:{id}});
      const t=NexusTimetable.starter({kind:'fixedDaily',name:'All day',start:'2020-01-01',end:'2099-01-01',periods:1,firstStart:0,periodMinutes:1435,schoolWeekdays:[1,2,3,4,5,6,7]});t.classes=[{id:'k1',name:'Typed long ago',colorHex:'#111111'}];t.periods[0].classID='k1';
      await S({type:'nxCal',op:'saveTimetable',args:{timetable:t,links:{k1:'2020'}}});await S({type:'nxOp',name:'setCourse',args:{id:'2020',patch:{nickname:'Life science'}}});return 1})()''' % json.dumps(KEY))
    for view, where in (('home', '.blk'), ('calendar?%7B%22view%22%3A%22day%22%7D', 'main')):
        c.ev(s, "location.hash='#%s';1" % view); check('a linked class goes by its course on ' + view.split('?')[0], until("const x=all('%s').map((e)=>e.textContent).join(' ');return /Life science/.test(x)&&!/Typed long ago/.test(x)" % where))
    # The same settings opened on Schoology's home page. What was typed was lost there, without a word (1.4.18 and 1.4.19).
    PORT = int(os.environ.get('NEXUS_E2E_PORT', '8443')); srv = synth.Site(synth.build(courses=2, top=1, depth=1, per_folder=1), latency=0, jitter=0, port=PORT)
    c.ev(sw, "chrome.storage.local.set({courses:[]}).then(()=>1)")
    s = c.attach(c.send('Target.createTarget', {'url': 'about:blank'})['targetId']); c.send('Page.enable', session=s)
    c.send('Emulation.setDeviceMetricsOverride', {'width': 1280, 'height': 1000, 'deviceScaleFactor': 1, 'mobile': False}, s)
    c.send('Page.navigate', {'url': 'https://test.schoology.com:%d/home#nexus/settings?%s' % (PORT, '%7B%22tab%22%3A%22schedule%22%7D')}, s)
    end = time.time() + 12
    while not c.frame(s, 'workspace') and time.time() < end: time.sleep(.1)
    s = c.frame(s, 'workspace')      # Nexus on a Schoology page is a frame of its own
    until("return all('main').length>0", 12)
    until("return all('button').some((b)=>b.textContent==='Create schedule')"); js("all('button').find((b)=>/^Rotating days/.test(b.textContent)).click()"); time.sleep(.5)
    js("all('button').find((b)=>b.textContent==='Create schedule').click()"); check('a schedule is made on Schoology\'s page', until("return all('.perclass').length===7"))
    tt = lambda: json.loads(c.ev(sw, "chrome.storage.local.get(null).then((r)=>JSON.stringify(Object.entries(r).filter(([k,v])=>k.startsWith('nx:cal:')&&k!==%s&&v.timetables).map(([k,v])=>Object.values(v.timetables)[0])[0]))" % json.dumps(KEY)))
    def put(find, v): js("const e=%s;if(!e)return;e.value='%s';e.dispatchEvent(new Event('change',{bubbles:true}))" % (find, v)); time.sleep(.6)
    label = lambda t: "all('[aria-label]').find((x)=>x.getAttribute('aria-label')==='%s')" % t
    under = lambda t: "all('label.field').find((x)=>x.querySelector('span')?.textContent.startsWith('%s')).querySelector('input,select')" % t
    # The page's own first reading brings the courses, and the box becomes a list of them. Wait for that, then type the name of a class that is none of them.
    until("return all('select.perclass').length===7", 12); put("all('select.perclass')[0]", 'type')
    put("all('input.perclass')[0]", 'Pottery'); js("for(let d=document;d;d=d.activeElement&&d.activeElement.shadowRoot)if(d.activeElement&&!d.activeElement.shadowRoot){d.activeElement.blur();break}"); time.sleep(.5); put(label('Room for Pottery'), 'B12'); put(label('Color for Pottery'), '#12ab34'); put(under('Name'), 'Second year'); put(under('First day'), '2026-08-26'); put(under('Last day'), '2027-06-10'); put(under('A day with no school'), 'keep')
    t = tt(); check('on Schoology\'s page a class, its room and its color are kept', [(x['name'], x.get('room'), x['colorHex']) for x in t['classes']], [('Pottery', 'B12', '#12ab34')])
    check('and the schedule\'s name, dates and rule', (t['name'], t['start'], t['end'], t['defaultClosure']), ('Second year', '2026-08-26', '2027-06-10', 'keep'))
finally: c.close(); srv and srv.stop()
print('RESULT: %d checks, %d failures' % (checks, failures)); sys.exit(1 if failures else 0)
