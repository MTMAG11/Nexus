#!/usr/bin/env python3
"""Update check: installs the PREVIOUS packaged beta as an unpacked extension, fills it with synthetic data, replaces the
files with the NEW package in the same folder (what a tester does), reloads the extension and checks that everything
survived. Uses a temporary Chrome profile and touches no real account.
Usage: tests/e2e/update.py <old-package.zip> <new-package.zip> <screenshot-folder>
"""
import sys, os, re, time, json, base64, struct, tempfile, zipfile, shutil
VER = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'version.json')))
sys.dont_write_bytecode = True   # Chrome will not load a folder holding __pycache__
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP

OLD, NEW, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
OLD_VERSION = sys.argv[4] if len(sys.argv) > 4 else '1.5.2'      # the technical version of OLD (1.5.2 is the 1.0.2 beta; 1.6.0 is the 1.1.0 beta)
MOVABLE = (1, 9, 26)      # 1.4.19
OWN = (1, 11, 0)          # 1.6.0: today's schedule has a switch of its own and places put under More count, so both stay exactly as they were chosen
_m = json.load(zipfile.ZipFile(OLD).open('manifest.json'))
# Until 2026-12-30 the technical number ran ahead of the public one (1.5.2 to 1.12.0); since then both are the same and began again at 1.5.0. A package with one number is later than every one with two.
SINCE = ((2,) if _m['version'] == _m['version_name'] else ()) + tuple(int(x) for x in _m['version'].split('.'))      # compared, never listed: a list left every later version unchecked
SCHEMA2 = SINCE != (1, 5, 2)
HISTORY = SINCE >= (1, 8)      # versions from 1.3.0 on keep grade history: it must come through untouched
OBSERVATIONS = [{'c': '101', 'p': '', 'l': 'B+', 'pct': 88.2, 'at': 1757000000000, 'src': 'schoology'},
                {'c': '101', 'p': '', 'l': 'A-', 'pct': 90.55, 'at': 1759000000000, 'src': 'schoology'},
                {'c': '101', 'p': 'Trimester 1', 'l': 'A', 'pct': 93.1, 'at': 1761000000000, 'src': 'schoology'},
                {'c': '102', 'p': '', 'l': 'B', 'pct': None, 'at': 1762000000000, 'src': 'entered'}]
ASSET = 'abcdef0123456789abcdef01'
PNG_URL = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg=='
# appearance choices an earlier version could have saved: they must look and behave the same afterwards
THEME = {'format': 'nexus-theme', 'version': 1, 'id': 'mine', 'name': 'Mine', 'base': 'dark', 'colors': {'accent': '#ff00aa', 'bg': '#101418', 'surface': '#1a2028'},
         'density': 'spacious', 'radius': 12, 'fontScale': 1.1, 'font': 'serif', 'background': {'enabled': True, 'opacity': 0.4, 'blur': 3, 'fit': 'cover', 'position': 'top'}}
STYLE = {'fit': 'contain', 'x': 20, 'y': 80, 'zoom': 1.5, 'brightness': 0.8, 'overlay': 0.4}
frame = lambda data, d: b'\x21\xf9\x04\x00' + struct.pack('<H', d) + b'\x00\x00' + b'\x2c' + struct.pack('<HHHHB', 0, 0, 1, 1, 0) + b'\x02\x02' + data + b'\x00'
ANIM = (b'GIF89a' + struct.pack('<HHBBB', 1, 1, 0x80, 0, 0) + bytes([255, 0, 0, 0, 0, 255]) + b'\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00' + frame(b'\x44\x01', 7) + frame(b'\x4c\x01', 11) + b'\x3b')
GIF_URL = 'data:image/gif;base64,' + base64.b64encode(ANIM).decode()
results = []
def check(name, ok, detail=''):
    results.append((name, bool(ok), detail)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)

def unpack(package, to):
    # The store's package carries no key, since the store adds its own. Only for this test it gets the betas', so that both have one identity, as they have in the store.
    zipfile.ZipFile(package).extractall(to); f = os.path.join(to, 'manifest.json'); m = json.load(open(f))
    if 'key' not in m: m['key'] = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'manifest.json')))['key']; json.dump(m, open(f, 'w'))

folder = tempfile.mkdtemp(prefix='nexus-installed-')
unpack(OLD, folder)
c = CDP(tempfile.mkdtemp()); c.vouch = True
try:
    ext = c.send('Extensions.loadUnpacked', {'path': folder})['id']
    check('the old beta loads from the folder with the usual id', ext == 'dnbacdgjknkfkiokddeebkfkaeeblbdd', ext)
    time.sleep(2)
    def sw():
        t = next((t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url']), None)
        return c.attach(t['targetId']) if t else None
    s = sw()
    man = json.loads(c.ev(s, 'JSON.stringify(chrome.runtime.getManifest())'))
    check('it is the old version (%s)' % OLD_VERSION, man['version'] == OLD_VERSION, man['version'])
    scope = 'test.schoology.com|12345'
    for _ in range(40):      # a busy computer takes its time to write the first settings
        cur = c.ev(s, "chrome.storage.local.get('nx:settings').then(r=>JSON.stringify(r['nx:settings']||null))")
        if cur and cur != 'null': break
        time.sleep(0.5)
    cur = json.loads(cur)
    if 'agreement' in cur: cur['agreement'] = {'v': 1, 'at': 1}      # from 1.4.14 on, finishing the welcome is agreeing
    cur.update({'onboarded': True, 'mode': 'redesigned', 'themeId': 'rose', 'overrides': {'accent': '#0e7490', 'density': 'compact'}, 'customThemes': [THEME],
                'dashboard': {**cur.get('dashboard', {}), 'coverHeight': 200}, 'nav': {**cur.get('nav', {}), 'layout': 'compact'}, 'images': {**cur.get('images', {}), 'animate': 'never'}})
    seed = {'nx:settings': cur, 'nx:scope': scope, 'nx:idHosts': {'test.schoology.com': True}, 'origin': 'https://test.schoology.com',
            'courses': [{'id': '101', 'name': 'AP Biology', 'listed': True}, {'id': '102', 'name': 'English 10', 'listed': True}],
            'items': {'9001': {'schoologyId': '9001', 'title': 'Cell lab', 'courseId': '101', 'courseName': 'AP Biology', 'due': time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + 86400)), 'url': 'https://test.schoology.com/assignment/9001', 'seenAt': 1}},
            'lastSync': {'at': int(time.time() * 1000) - 600000, 'status': 'done', 'mode': 'quick'},
            'nx:data:' + scope: {'v': 1, 'notes': {'a:9001': {'text': 'bring goggles', 'at': 5}}, 'bookmarks': [{'id': 'b1', 'key': '', 'title': 'Syllabus', 'url': 'https://test.schoology.com/doc/1', 'courseId': '101', 'label': '', 'at': 1}],
                                  'completed': {'9001': 123}, 'courses': {'101': {'nickname': 'Bio', 'color': '#b91c1c', 'icon': '', 'pinned': True, 'hidden': False, 'order': 0, 'cover': GIF_URL}, '102': {'nickname': '', 'color': '', 'icon': '', 'pinned': False, 'hidden': False, 'order': 1, 'cover': GIF_URL}},
                                  'sims': {'101': [{'id': 's1', 'name': 'What if', 'changes': {}, 'added': [], 'removed': []}]}, 'official': {}, 'gradeConfig': {}, 'gpaCourses': [], 'history': [], 'recent': [], 'searches': [], 'seenGrades': {}}}
    if SCHEMA2:      # a 1.1.0 install already keeps pictures as one stored copy; add what an earlier grades screen could have saved
        dd = seed['nx:data:' + scope]
        for k in ('101', '102'): dd['courses'][k]['cover'] = 'asset:' + ASSET
        dd['official'] = {'101': 91.5}
        dd['gpaCourses'] = [{'id': 'g1', 'courseId': '101', 'name': 'AP Biology', 'letter': 'A', 'percent': None, 'credits': 1, 'level': 'ap', 'include': True}]
        seed['nx:schema'] = 2; seed['nx:img:' + scope + ':' + ASSET] = GIF_URL
    seed['nx:bg'] = PNG_URL
    seed['nx:data:' + scope]['courses']['101'].update({'coverStyle': STYLE, 'coverHeight': 180})
    # a discussion with a tick and a note: from 1.3.5 it has an id of its own
    seed['items']['9002'] = {'schoologyId': '9002', 'title': 'Debate', 'courseId': '102', 'courseName': 'English 10', 'kind': 'discussion', 'url': 'https://test.schoology.com/course/102/materials/discussion/view/9002', 'seenAt': 1}
    seed['nx:data:' + scope]['completed']['9002'] = 456
    seed['nx:data:' + scope]['notes']['a:9002'] = {'text': 'reply to two posts', 'at': 6}
    if HISTORY:
        cur['features']['gradeHistory'] = True
        seed['nx:data:' + scope]['gradeHistory'] = OBSERVATIONS
        # a real grade next to an estimate the old GPA tool saved
        seed['nx:data:' + scope]['officialGrades'] = {'102': {'letter': 'B+', 'percent': 88, 'period': '', 'at': 1, 'src': 'schoology'}}
        seed['nx:data:' + scope]['gpaCourses'].append({'id': 'g2', 'courseId': '102', 'name': 'English 10', 'letter': 'A', 'percent': None, 'credits': 1, 'level': 'regular', 'include': True, 'calculated': True})
    SCHEDULE = {'events': [{'n': 'AP Biology', 's': 1000000, 'e': 4000000, 'z': '', 'x': [], 'r': {'f': 'WEEKLY', 'i': 1, 'until': 0, 'count': 0, 'days': [1, 3], 'w': 0}}], 'map': {'AP Biology': '101'}, 'at': 1760000000000}
    if SINCE >= (1, 8, 6):      # what 1.3.6 and later could have saved: a library cover, favorites, a palette, a timetable
        seed['courses'].append({'id': '103', 'name': 'World History', 'listed': True})
        seed['nx:data:' + scope]['courses']['103'] = {'nickname': '', 'color': '#123456', 'icon': '', 'pinned': False, 'hidden': False, 'order': 2, 'cover': 'lib:lighthouse-ink'}
        seed['nx:data:' + scope]['schedule'] = SCHEDULE
        cur['media'] = {'favorites': ['lighthouse-ink', 'swell-ember'], 'recent': ['lighthouse-ink']}
        cur['palettes'] = [{'id': 'p1', 'name': 'Mine', 'colors': {'accent': '#aa3355'}}]
    if SINCE >= (1, 8, 7):      # 1.3.7 on: the chosen home screen
        cur.setdefault('dashboard', {})['layout'] = 'day'
    ARRANGED = SINCE >= MOVABLE      # panels could be moved and hidden; a list of hidden places could be stored but did nothing
    if ARRANGED:
        cur['dashboard'].update({'arrange': {'day': [['courses', 'grades'], ['todo', 'week']]}, 'flip': True, 'off': ['week']}); cur['nav']['hidden'] = ['library']
    c.ev(s, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(seed))
    kept = json.loads(c.ev(s, "chrome.storage.local.get('nx:settings').then(r=>JSON.stringify(r['nx:settings']))"))
    before = json.loads(c.ev(s, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r).sort()))"))
    check('the old install is on the expected storage format', json.loads(c.ev(s, "chrome.storage.local.get('nx:schema').then(r=>JSON.stringify(r['nx:schema']))")) == (2 if SCHEMA2 else 1))

    # the tester replaces the files in the SAME folder, then reloads the extension
    for name in os.listdir(folder):
        p = os.path.join(folder, name); shutil.rmtree(p) if os.path.isdir(p) else os.remove(p)
    unpack(NEW, folder)
    # "Reload" on chrome://extensions: the extension is unloaded and loaded again from the same folder, same profile
    ext2 = c.send('Extensions.loadUnpacked', {'path': folder})['id']
    check('reloading from the same folder gives the same extension id', ext2 == ext, ext2)
    time.sleep(2)
    # the extension's own page can read storage and wake the worker like a Schoology tab would
    for attempt in range(6):
        wake = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/popup.html' % ext})['targetId']; s2 = c.attach(wake); c.send('Page.enable', session=s2); time.sleep(3)
        if c.ev(s2, "typeof chrome.runtime.sendMessage") == 'function': break
        print('   (page not an extension page yet:', c.ev(s2, 'location.href')[:60], ')'); c.send('Target.closeTarget', {'targetId': wake}); time.sleep(2)
    c.ev(s2, "chrome.runtime.sendMessage({type:'nxSettings', patch:{}}).then(r=>JSON.stringify(r))")
    man = json.loads(c.ev(s2, 'JSON.stringify([chrome.runtime.id, chrome.runtime.getManifest().version, chrome.runtime.getManifest().version_name])'))
    check('after replacing the files and reloading, it is the version in version.json with the same extension id', man == [ext, VER['extension']['public'], VER['extension']['public']], man)
    for _ in range(15):
        if json.loads(c.ev(s2, "chrome.storage.local.get('nx:schema').then(r=>JSON.stringify(r['nx:schema']||0))")) == 2: break
        time.sleep(1)
    allv = json.loads(c.ev(s2, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
    check('the storage format was upgraded (schema 2)', allv.get('nx:schema') == 2)
    st = allv['nx:settings']
    check('appearance mode, theme, accent and density are preserved, and the tour is not repeated', [st['mode'], st['themeId'], st['overrides'], st['onboarded']] == ['redesigned', 'rose', {'accent': '#0e7490', 'density': 'compact'}, True], st)
    check('pictures to remain off-network: pictures from the internet start disabled for upgraders', st['images']['remote'] is False)
    d = allv['nx:data:' + scope]
    mine_theme = (st.get('customThemes') or [{}])[0]
    check('a saved theme of your own, the background picture, navigation, cover height and animation choice are unchanged',
          [mine_theme.get('id'), mine_theme.get('colors', {}).get('accent'), mine_theme.get('colors', {}).get('bg'), mine_theme.get('radius'), mine_theme.get('font'), mine_theme.get('background', {}).get('position'), st['nav']['layout'], st['dashboard']['coverHeight'], st['images']['animate'], allv.get('nx:bg') == PNG_URL]
          == ['mine', '#ff00aa', '#101418', 12, 'serif', 'top', 'compact', 200, 'never', True], (mine_theme, st.get('nav'), st.get('dashboard'), st.get('images')))
    check('cover position, zoom and per-course cover height are unchanged', [d['courses']['101'].get('coverStyle'), d['courses']['101'].get('coverHeight')] == [STYLE, 180], d['courses']['101'])
    check('course names, colors, pinning and order are preserved', [d['courses']['101'][k] for k in ('nickname', 'color', 'pinned', 'order')] == ['Bio', '#b91c1c', True, 0], d['courses']['101'])
    check('notes, bookmarks, completion and what-if scenarios are preserved', d['notes']['a:9001']['text'] == 'bring goggles' and d['bookmarks'][0]['title'] == 'Syllabus' and d['completed'] == {'9001': 123, 'd9002': 456} and d['notes']['a:d9002']['text'] == 'reply to two posts' and 'a:9002' not in d['notes'] and sorted(allv['items']) == ['9001', 'd9002'] and d['sims']['101'][0]['name'] == 'What if')
    ids = [d['courses'][k]['cover'] for k in ('101', '102')]
    assets = {k: v for k, v in allv.items() if k.startswith('nx:img:')}
    check('both covers point at ONE stored copy of the GIF (no duplicate), byte for byte', ids[0] == ids[1] and ids[0].startswith('asset:') and len(assets) == 1 and base64.b64decode(list(assets.values())[0].split(',')[1]) == ANIM, (ids, list(assets)))
    if HISTORY:
        check('grade history is still switched on, and every observation is unchanged', st['features']['gradeHistory'] is True and d['gradeHistory'] == OBSERVATIONS, [st['features'].get('gradeHistory'), d.get('gradeHistory')])
        check('an official grade, a GPA row with a level and the legacy fields survive', [d['official'], d['gpaCourses'][0]['level']] == [{'101': 91.5}, 'ap'], d.get('gpaCourses'))
    elif SCHEMA2:
        check('V1.2.0: an official grade, a GPA row with a level and the legacy fields survive; new grade data starts empty', [d['official'], d['gpaCourses'][0]['level'], d.get('gradeHistory', []), d.get('officialGrades', {}), d.get('gpaConfig')] == [{'101': 91.5}, 'ap', [], {}, None], [d.get('official'), d.get('gpaCourses'), d.get('gradeHistory'), d.get('officialGrades'), d.get('gpaConfig')])
        check('V1.2.0: the saved cover height stays, the newer dashboard settings have their defaults and no grade history is switched on', [st.get('dashboard', {}).get('coverHeight', 112), st.get('dashboard', {}).get('showCodes', False), st['features'].get('gradeHistory', False)] == [200, False, False], st.get('dashboard'))
    if ARRANGED:
        dash = st['dashboard']
        check('a Home arranged in the old version is arranged the same, nothing switches back on, and the bar still holds every place', [[[x for x in col if x in ('courses', 'grades', 'todo', 'week')] for col in dash['arrange']['day']][:2], dash['flip'], dash['off'], dash['showPeriod'], st['nav']['hidden']] == [[['courses', 'grades'], ['todo', 'week']], True, ['week'], *([True, ['library']] if SINCE >= OWN else [False, []])], [dash, st['nav']])
    if SINCE >= (1, 8, 6):
        d3 = d['courses']['103']
        check('V1.3.6: a library cover, its course color, favorites, recent pictures and palettes are unchanged', [d3['cover'], d3['color'], st.get('media'), st.get('palettes')] == ['lib:lighthouse-ink', '#123456', {**kept.get('media'), 'themes': []}, kept.get('palettes')], [d3, st.get('media'), st.get('palettes')])
        check('V1.3.6: the imported timetable and its course links are unchanged', (d.get('schedule') or {}).get('map') == SCHEDULE['map'] and [e['n'] for e in d['schedule']['events']] == ['AP Biology'] and d['schedule']['events'][0]['r']['days'] == [1, 3], d.get('schedule'))
        want = ('day',) if SINCE >= (1, 8, 7) else ('', 'courses')
        check('an existing student keeps the home screen they had', st.get('dashboard', {}).get('layout', '') in want, st.get('dashboard'))
        check('the new workspace choices start with everything on', [st.get('dashboard', {}).get('off', []), st.get('dashboard', {}).get('defaultArt', '')] == [['week'] if ARRANGED else [], ''], st.get('dashboard'))
    check('sharing done marks starts off: nothing is stamped or sent for marks that were already here', d.get('shared') == {'linked': False, 'confirmed': False, 'values': {}}, d.get('shared'))
    check('collected assignments and the account scope are untouched', allv['items']['9001']['title'] == 'Cell lab' and allv['nx:scope'] == scope)
    # open Nexus (the extension's own page): no welcome tour, the card shows the picture, What's new appears once
    tid = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % ext})['targetId']; p = c.attach(tid); c.send('Page.enable', session=p); time.sleep(3)
    body = c.ev(p, 'document.body.innerText')
    check('Nexus opens on the dashboard, with no welcome tour and the renamed course', 'Welcome' not in body and 'Bio' in body, body[:200])
    # animation is set to "never" above, so the GIF is shown as one still frame
    check('the course card draws the migrated GIF, held still because animation is off', c.ev(p, "(()=>{const w=document.querySelector('article.ccard .cover .cimg');const cv=w&&w.querySelector('canvas');return !!cv && cv.width>0 && w.dataset.state==='still'})()"))
    check('a small What’s new notice is shown', 'what’s new' in body.lower())
    c.ev(p, "(()=>{const b=[...document.querySelectorAll('[aria-label=\"What is new\"] button')].find(e=>e.textContent==='Dismiss');b.click();return true})()")
    for _ in range(20):      # up to ten seconds: on a busy Mac writing it down takes longer than on a quiet one
        time.sleep(.5); st = json.loads(c.ev(s2, "chrome.storage.local.get('nx:settings').then(r=>JSON.stringify(r['nx:settings']))"))
        if st['seenVersion'].startswith(VER['extension']['public']) and 'what’s new' not in c.ev(p, 'document.body.innerText').lower(): break
    check('dismissing it is remembered', re.fullmatch(re.escape(VER['extension']['public']) + r'-\d{4}-\d\d-\d\d', st['seenVersion']) and 'what’s new' not in c.ev(p, 'document.body.innerText').lower())
    c.send('Page.reload', session=p); time.sleep(3)
    check('it does not come back after a reload', 'what’s new' not in c.ev(p, 'document.body.innerText').lower() and 'Welcome' not in c.ev(p, 'document.body.innerText'))
    c.shot(p, OUT + '/update-after.png')
    if HISTORY:
        clicked = lambda label: c.ev(p, "(()=>{const b=[...document.querySelectorAll('button,a,[role=tab]')].find(e=>e.textContent.trim()===%s);if(!b)return false;b.click();return true})()" % json.dumps(label))
        opened = clicked('Grades'); time.sleep(1.5); tab = clicked('History'); time.sleep(1.5)
        dots = c.ev(p, "document.querySelectorAll('svg.gchart circle').length")
        listed = c.ev(p, 'document.body.innerText')
        check('the History graph draws the two course-total observations', opened and tab and dots == 2 and '90.55%' in listed and '88.2%' in listed, (opened, tab, dots))
        c.shot(p, OUT + '/update-history.png')
        read = lambda: json.loads(c.ev(s2, "chrome.storage.local.get('nx:data:%s').then(r=>JSON.stringify(r['nx:data:%s'].gradeHistory))" % (scope, scope)))
        op = "chrome.runtime.sendMessage({type:'nxOp', name:'setOfficialGrade', args:{courseId:'101', letter:'A', percent:94, period:'', record:true}}).then(r=>JSON.stringify(r))"
        c.ev(s2, op); c.ev(s2, op); time.sleep(1)
        now = read()
        check('a new observation is added once, after the old ones, which are unchanged', now[:4] == OBSERVATIONS and len(now) == 5 and now[4]['pct'] == 94, now)
        c.send('Extensions.loadUnpacked', {'path': folder}); time.sleep(3)
        wake = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/popup.html' % ext})['targetId']; s2 = c.attach(wake); c.send('Page.enable', session=s2); time.sleep(3)
        check('another reload changes and duplicates nothing', read() == now, read())
    if HISTORY:
        t = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % ext})['targetId']; p = c.attach(t); c.send('Page.enable', session=p); time.sleep(3)
        clicked('Grades'); time.sleep(1.5); clicked('GPA'); time.sleep(1.5)
        body = c.ev(p, 'document.body.innerText')
        check('GPA uses the Schoology grade, not the saved estimate', 'English 10' in body and 'Estimated from scores' not in body and 'estimates from scores' not in body, body[:600])
        c.shot(p, OUT + '/update-gpa.png')
    # 1.4.0: the calendar starts empty after an upgrade, works at once, and is part of the complete backup
    empty = json.loads(c.ev(s2, "chrome.storage.local.get('nx:cal').then(r=>JSON.stringify(r['nx:cal']||null))"))
    check('an upgrade starts with no calendar data and sharing off', empty is None or (not empty.get('events') and not empty.get('shared', {}).get('on')), empty)
    ev = json.loads(c.ev(s2, "chrome.runtime.sendMessage({type:'nxCal', op:'saveEvent', args:{event:{title:'Dentist', start:'2027-03-02T10:00', end:'2027-03-02T11:00', allDay:false}}}).then(r=>JSON.stringify(r))"))
    tt = json.loads(c.ev(s2, "JSON.stringify(NexusTimetable.starter({kind:'alternatingDays', name:'Year', start:'2026-09-01', end:'2027-06-15'}))"))
    st = json.loads(c.ev(s2, "chrome.runtime.sendMessage({type:'nxCal', op:'saveTimetable', args:{timetable:%s}}).then(r=>JSON.stringify(r))" % json.dumps(tt)))
    check('after the upgrade an event and a schedule can be saved', ev.get('ok') is True and st.get('ok') is True, (ev, st))
    after = json.loads(c.ev(s2, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r).sort()))"))
    # a complete backup of the upgraded install, restored into a clean profile
    saved = json.loads(c.ev(s2, "chrome.runtime.sendMessage({type:'nxBackup', everyAccount:true}).then(r=>JSON.stringify(r))"))
    check('the upgraded install exports a complete backup', saved.get('ok') is True, saved.get('error'))
    mine = json.loads(c.ev(s2, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
    other = tempfile.mkdtemp(prefix='nexus-clean-'); unpack(NEW, other)
    c2 = CDP(tempfile.mkdtemp())
    try:
        c2.send('Extensions.loadUnpacked', {'path': other}); time.sleep(2)
        t = c2.send('Target.createTarget', {'url': 'chrome-extension://%s/src/popup.html' % ext})['targetId']; q = c2.attach(t); c2.send('Page.enable', session=q); time.sleep(3)
        got = json.loads(c2.ev(q, "chrome.runtime.sendMessage({type:'nxRestore', text:%s, prefer:'here', settings:true}).then(r=>JSON.stringify(r))" % json.dumps(saved['text'])))
        check('it restores into a clean install', got.get('ok') is True, got.get('error'))
        back = json.loads(c2.ev(q, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
        a, b = mine['nx:data:' + scope], back.get('nx:data:' + scope, {})
        fields = ['notes', 'bookmarks', 'completed', 'sims', 'official', 'officialGrades', 'gradeHistory', 'gradeChanges', 'gradeConfig']
        diff = [f for f in fields if (a.get(f) or None) != (b.get(f) or None)]
        check('every saved value comes back unchanged', not diff, {f: (a.get(f), b.get(f)) for f in diff})
        pick = lambda x: {k: [v.get(n) for n in ('nickname', 'color', 'pinned', 'hidden', 'order', 'cover')] for k, v in x['courses'].items()}
        gpa = lambda x: [[r.get(n) for n in ('courseId', 'letter', 'credits', 'level')] for r in x.get('gpaCourses', [])]
        imgs = lambda x: {k: v for k, v in x.items() if k.startswith('nx:img:')}
        prefs = lambda x: [x['nx:settings']['themeId'], x['nx:settings']['overrides'], x['nx:settings']['features'].get('gradeHistory', False)]
        parts = {'courses': (pick(a), pick(b)), 'gpa': (gpa(a), gpa(b)), 'pictures': (sorted(imgs(mine)), sorted(imgs(back))), 'picture bytes': (imgs(mine) == imgs(back), True), 'settings': (prefs(mine), prefs(back))}
        diff = {k: v for k, v in parts.items() if v[0] != v[1]}
        check('course customisation, GPA entries, pictures and theme come back', not diff, diff)
        cal_a, cal_b = mine.get('nx:cal:' + str(mine.get('nx:scope'))) or mine.get('nx:cal') or {}, back.get('nx:cal:' + str(mine.get('nx:scope'))) or back.get('nx:cal') or {}
        names = lambda x: sorted(e['title'] for e in (x.get('events') or {}).values())
        check('the calendar comes back in a clean install, with sharing still off', names(cal_a) == names(cal_b) == ['Dentist'] and len(cal_b.get('timetables') or {}) == 1 and not (cal_b.get('shared') or {}).get('on'), (names(cal_a), names(cal_b)))
    finally:
        c2.close(); shutil.rmtree(other, ignore_errors=True)
    check('no user data key was lost (only the new picture asset was added)', [k for k in before if k not in after] == [], [k for k in before if k not in after])
finally:
    c.close()
fails = [r for r in results if not r[1]]
print('RESULT: %d checks, %d failures' % (len(results), len(fails)))
sys.exit(1 if fails else 0)
