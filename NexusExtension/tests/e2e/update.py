#!/usr/bin/env python3
"""Update check: installs the PREVIOUS packaged beta as an unpacked extension, fills it with synthetic data, replaces the
files with the NEW package in the same folder (what a tester does), reloads the extension and checks that everything
survived. Uses a temporary Chrome profile and touches no real account.
Usage: tests/e2e/update.py <old-package.zip> <new-package.zip> <screenshot-folder>
"""
import sys, os, time, json, base64, struct, tempfile, zipfile, shutil
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP

OLD, NEW, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
frame = lambda data, d: b'\x21\xf9\x04\x00' + struct.pack('<H', d) + b'\x00\x00' + b'\x2c' + struct.pack('<HHHHB', 0, 0, 1, 1, 0) + b'\x02\x02' + data + b'\x00'
ANIM = (b'GIF89a' + struct.pack('<HHBBB', 1, 1, 0x80, 0, 0) + bytes([255, 0, 0, 0, 0, 255]) + b'\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00' + frame(b'\x44\x01', 7) + frame(b'\x4c\x01', 11) + b'\x3b')
GIF_URL = 'data:image/gif;base64,' + base64.b64encode(ANIM).decode()
results = []
def check(name, ok, detail=''):
    results.append((name, bool(ok), detail)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)

folder = tempfile.mkdtemp(prefix='nexus-installed-')
zipfile.ZipFile(OLD).extractall(folder)
c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': folder})['id']
    check('the old beta loads from the folder with the usual id', ext == 'dnbacdgjknkfkiokddeebkfkaeeblbdd', ext)
    time.sleep(2)
    def sw():
        t = next((t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url']), None)
        return c.attach(t['targetId']) if t else None
    s = sw()
    man = json.loads(c.ev(s, 'JSON.stringify(chrome.runtime.getManifest())'))
    check('it is the old version (1.5.2)', man['version'] == '1.5.2', man['version'])
    scope = 'test.schoology.com|12345'
    cur = json.loads(c.ev(s, "chrome.storage.local.get('nx:settings').then(r=>JSON.stringify(r['nx:settings']))"))
    cur.update({'onboarded': True, 'mode': 'redesigned', 'themeId': 'rose', 'overrides': {'accent': '#0e7490', 'density': 'compact'}})
    seed = {'nx:settings': cur, 'nx:scope': scope, 'nx:idHosts': {'test.schoology.com': True}, 'origin': 'https://test.schoology.com',
            'courses': [{'id': '101', 'name': 'AP Biology', 'listed': True}, {'id': '102', 'name': 'English 10', 'listed': True}],
            'items': {'9001': {'schoologyId': '9001', 'title': 'Cell lab', 'courseId': '101', 'courseName': 'AP Biology', 'due': time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + 86400)), 'url': 'https://test.schoology.com/assignment/9001', 'seenAt': 1}},
            'lastSync': {'at': int(time.time() * 1000) - 600000, 'status': 'done', 'mode': 'quick'},
            'nx:data:' + scope: {'v': 1, 'notes': {'a:9001': {'text': 'bring goggles', 'at': 5}}, 'bookmarks': [{'id': 'b1', 'key': '', 'title': 'Syllabus', 'url': 'https://test.schoology.com/doc/1', 'courseId': '101', 'label': '', 'at': 1}],
                                  'completed': {'9001': 123}, 'courses': {'101': {'nickname': 'Bio', 'color': '#b91c1c', 'icon': '', 'pinned': True, 'hidden': False, 'order': 0, 'cover': GIF_URL}, '102': {'nickname': '', 'color': '', 'icon': '', 'pinned': False, 'hidden': False, 'order': 1, 'cover': GIF_URL}},
                                  'sims': {'101': [{'id': 's1', 'name': 'What if', 'changes': {}, 'added': [], 'removed': []}]}, 'official': {}, 'gradeConfig': {}, 'gpaCourses': [], 'history': [], 'recent': [], 'searches': [], 'seenGrades': {}}}
    c.ev(s, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(seed))
    before = json.loads(c.ev(s, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r).sort()))"))
    check('1.0.2 keeps the picture inside the account data (schema 1)', json.loads(c.ev(s, "chrome.storage.local.get('nx:schema').then(r=>JSON.stringify(r['nx:schema']))")) == 1)

    # the tester replaces the files in the SAME folder, then reloads the extension
    for name in os.listdir(folder):
        p = os.path.join(folder, name); shutil.rmtree(p) if os.path.isdir(p) else os.remove(p)
    zipfile.ZipFile(NEW).extractall(folder)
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
    check('after replacing the files and reloading, it is 1.5.3 / 1.0.3 with the same extension id', man == [ext, '1.5.3', '1.0.3'], man)
    for _ in range(15):
        if json.loads(c.ev(s2, "chrome.storage.local.get('nx:schema').then(r=>JSON.stringify(r['nx:schema']||0))")) == 2: break
        time.sleep(1)
    allv = json.loads(c.ev(s2, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
    check('the storage format was upgraded (schema 2)', allv.get('nx:schema') == 2)
    st = allv['nx:settings']
    check('appearance mode, theme, accent and density are preserved, and the tour is not repeated', [st['mode'], st['themeId'], st['overrides'], st['onboarded']] == ['redesigned', 'rose', {'accent': '#0e7490', 'density': 'compact'}, True], st)
    check('pictures to remain off-network: pictures from the internet start disabled for upgraders', st['images']['remote'] is False)
    d = allv['nx:data:' + scope]
    check('course names, colours, pinning and order are preserved', [d['courses']['101'][k] for k in ('nickname', 'color', 'pinned', 'order')] == ['Bio', '#b91c1c', True, 0], d['courses']['101'])
    check('notes, bookmarks, completion and what-if scenarios are preserved', d['notes']['a:9001']['text'] == 'bring goggles' and d['bookmarks'][0]['title'] == 'Syllabus' and d['completed'] == {'9001': 123} and d['sims']['101'][0]['name'] == 'What if')
    ids = [d['courses'][k]['cover'] for k in ('101', '102')]
    assets = {k: v for k, v in allv.items() if k.startswith('nx:img:')}
    check('both covers now point at ONE stored copy of the GIF (no duplicate), byte for byte', ids[0] == ids[1] and ids[0].startswith('asset:') and len(assets) == 1 and base64.b64decode(list(assets.values())[0].split(',')[1]) == ANIM, (ids, list(assets)))
    check('collected assignments and the account scope are untouched', allv['items']['9001']['title'] == 'Cell lab' and allv['nx:scope'] == scope)
    # open Nexus (the extension's own page): no welcome tour, the card shows the picture, What's new appears once
    tid = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % ext})['targetId']; p = c.attach(tid); c.send('Page.enable', session=p); time.sleep(3)
    body = c.ev(p, 'document.body.innerText')
    check('Nexus opens on the dashboard, with no welcome tour and the renamed course', 'Welcome' not in body and 'Bio' in body, body[:200])
    check('the course card draws the migrated GIF', c.ev(p, "(()=>{const i=document.querySelector('article.ccard .cover .cimg img');return !!i && i.naturalWidth>0})()"))
    check('a small What’s new notice is shown', 'what’s new' in body.lower())
    c.ev(p, "(()=>{const b=document.querySelector('[aria-label=\"What is new\"] button');b.click();return true})()"); time.sleep(1.5)
    st = json.loads(c.ev(s2, "chrome.storage.local.get('nx:settings').then(r=>JSON.stringify(r['nx:settings']))"))
    check('dismissing it is remembered', st['seenVersion'] == '1.0.3' and 'what’s new' not in c.ev(p, 'document.body.innerText').lower())
    c.send('Page.reload', session=p); time.sleep(3)
    check('it does not come back after a reload', 'what’s new' not in c.ev(p, 'document.body.innerText').lower() and 'Welcome' not in c.ev(p, 'document.body.innerText'))
    c.shot(p, OUT + '/update-after.png')
    after = json.loads(c.ev(s2, "chrome.storage.local.get(null).then(r=>JSON.stringify(Object.keys(r).sort()))"))
    check('no user data key was lost (only the new picture asset was added)', [k for k in before if k not in after] == [], [k for k in before if k not in after])
finally:
    c.close()
fails = [r for r in results if not r[1]]
print('RESULT: %d checks, %d failures' % (len(results), len(fails)))
sys.exit(1 if fails else 0)
