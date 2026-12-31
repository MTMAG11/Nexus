#!/usr/bin/env python3
"""The numbers began again at 1.5.0, so a tester on manifest 1.10.0 to 1.12.0 gets a LOWER number. This does it as a tester does, in a real Chrome with invented data:
the new files over the old ones and the Reload button of chrome://extensions; and Load unpacked from another folder. Every stored value must be the same before and after.
Usage: tests/e2e/restart.py <new-package.zip> <old-package.zip> ...
"""
import sys, os, time, json, tempfile, zipfile, shutil
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP
NEW, OLDS = sys.argv[1], sys.argv[2:]; bad = n = 0
def check(name, ok, detail=''):
    global bad, n; n += 1; bad += not ok; print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)[:600]), flush=True)
ver = lambda z: json.loads(zipfile.ZipFile(z).read('manifest.json'))['version']; named = lambda z: json.loads(zipfile.ZipFile(z).read('manifest.json'))['version_name']      # the name is what chrome://extensions shows
SCOPE = 'test.schoology.com|12345'
ADDED = tuple('/nx:settings/dashboard/%s: None -> ' % x for x in ('progress', 'showFeedback', 'soon'))      # settings 1.7.0 did not have: they may appear, nothing that was there may change
def seed(cur):
    cur.update({'onboarded': True, 'mode': 'redesigned', 'themeId': 'popup', 'seenVersion': '1.6.1', 'keep': ['fonts']}); cur['features']['gradeHistory'] = True; cur['themeTweaks'] = {'popup': {'cardRadius': 22}}
    if 'agreement' in cur: cur['agreement'] = {'v': 1, 'at': 1}
    cur['dashboard']['off'] = ['grades']; cur['media'] = {**cur.get('media', {}), 'favorites': ['lighthouse-ink']}
    return {'nx:settings': cur, 'nx:scope': SCOPE, 'nx:idHosts': {'test.schoology.com': True}, 'origin': 'https://test.schoology.com', 'courses': [{'id': '101', 'name': 'Biology', 'listed': True}],
            'items': {'9001': {'schoologyId': '9001', 'title': 'Cell lab', 'courseId': '101', 'courseName': 'Biology', 'due': '2027-03-02T23:59', 'url': 'https://test.schoology.com/assignment/9001', 'seenAt': 1}},
            'nx:img:' + SCOPE + ':abcdef0123456789abcdef01': 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==',
            'nx:data:' + SCOPE: {'v': 1, 'notes': {'a:9001': {'text': 'bring goggles', 'at': 5}}, 'bookmarks': [{'id': 'b1', 'key': '', 'title': 'Syllabus', 'url': 'https://test.schoology.com/doc/1', 'courseId': '101', 'label': '', 'at': 1}],
                'completed': {'9001': 123}, 'starred': {'9001': 7}, 'courses': {'101': {'nickname': 'Bio', 'color': '#b91c1c', 'icon': '', 'pinned': True, 'hidden': False, 'order': 0, 'cover': 'asset:abcdef0123456789abcdef01'}},
                'official': {'101': 91.5}, 'gradeHistory': [{'c': '101', 'p': '', 'l': 'A-', 'pct': 90.55, 'at': 1759000000000, 'src': 'schoology'}, {'c': '101', 'p': '', 'l': 'A', 'pct': 93.1, 'at': 1761000000000, 'src': 'schoology'}],
                'gpaCourses': [{'id': 'g1', 'courseId': '101', 'name': 'Biology', 'letter': 'A', 'percent': None, 'credits': 1, 'level': 'ap', 'include': True}], 'sims': {'101': [{'id': 's1', 'name': 'What if', 'changes': {}, 'added': [], 'removed': []}]}}}
def paths(a, b, at=''):      # where two stored values differ, by name: whole values would hide it
    if isinstance(a, dict) and isinstance(b, dict): return [x for k in sorted({*a, *b}) for x in paths(a.get(k), b.get(k), at + '/' + k)]
    return [] if a == b else ['%s: %r -> %r' % (at, a, b)]
def lay(z, folder):
    for f in os.listdir(folder): p = os.path.join(folder, f); shutil.rmtree(p) if os.path.isdir(p) else os.remove(p)
    zipfile.ZipFile(z).extractall(folder)
def trip(old, other):
    how = 'Load unpacked from another folder' if other else 'files replaced, Reload pressed'; name = '%s to %s, %s: ' % (ver(old), ver(NEW), how)
    a, b, prof = tempfile.mkdtemp(prefix='nexus-a-'), tempfile.mkdtemp(prefix='nexus-b-'), tempfile.mkdtemp(); c = CDP(prof); c.vouch = True
    def page(url):
        s = c.attach(c.send('Target.createTarget', {'url': url})['targetId']); c.send('Page.enable', session=s); time.sleep(2); return s
    try:
        lay(old, a); ext = c.send('Extensions.loadUnpacked', {'path': a})['id']; app = 'chrome-extension://%s/src/popup.html' % ext; time.sleep(2)
        s = page(app); grab = lambda s: json.loads(c.ev(s, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
        c.ev(s, "chrome.runtime.sendMessage({type:'nxSettings', patch:{}}).then(()=>1)"); c.ev(s, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(seed(grab(s)['nx:settings'])))
        # what the old version itself makes of it, so that only the change of version is measured
        c.ev(s, "chrome.runtime.sendMessage({type:'nxSettings', patch:{voice:'plain'}}).then(()=>1)")
        c.ev(s, "chrome.runtime.sendMessage({type:'nxCal', op:'saveEvent', args:{event:{title:'Dentist', start:'2027-03-02T10:00', end:'2027-03-02T11:00', allDay:false}}}).then(()=>1)"); time.sleep(1.5)
        page('chrome-extension://%s/src/app/app.html' % ext); time.sleep(2); was = grab(s)      # Home opened once in the old version: it writes its defaults then, in any version
        m = page('chrome://extensions')
        if not os.environ.get('NO_DEV'): c.ev(m, "chrome.developerPrivate.updateProfileConfiguration({inDeveloperMode:true}).then(()=>1)")      # as every tester has it: without it Chrome switches unpacked extensions off
        if other: lay(NEW, b); c.send('Extensions.loadUnpacked', {'path': b})
        else: lay(NEW, a); c.ev(m, "chrome.developerPrivate.reload('%s',{failQuietly:false}).then(()=>1)" % ext)
        time.sleep(3); info = json.loads(c.ev(m, "chrome.developerPrivate.getExtensionInfo('%s').then(i=>JSON.stringify([i.version,i.state,(i.manifestErrors||[]).length,(i.runtimeErrors||[]).length,i.prettifiedPath||i.path]))" % ext))
        check(name + 'Chrome runs it, the same extension, switched on and without an error', info[:4] == [named(NEW), 'ENABLED', 0, 0], info)
        s = page(app); c.ev(s, "chrome.runtime.sendMessage({type:'nxSettings', patch:{}}).then(()=>1)"); time.sleep(1.5); now = grab(s)
        lost = [k for k in was if k not in now]; diff = [x for x in paths(was, {k: now.get(k) for k in was}) if not x.startswith(ADDED)]
        check(name + 'all %d stored entries are the same, but for the new settings' % len(was), not lost and not diff, (lost, diff))
        d = page('chrome-extension://%s/src/app/app.html' % ext); body = c.ev(d, 'document.body.innerText')
        check(name + 'Home opens with the course as named, no welcome, and says once what is new', 'Bio' in body and 'Welcome' not in body and 'what’s new' in body.lower(), body[:300])
        c.ev(m, "chrome.developerPrivate.reload('%s',{failQuietly:false}).then(()=>1)" % ext); time.sleep(2.5); s = page(app); again = grab(s)
        check(name + 'pressing Reload again changes nothing', not (d2 := paths({k: now[k] for k in was}, {k: again.get(k) for k in was})), d2)
    finally:
        c.close()
        for x in (a, b): shutil.rmtree(x, ignore_errors=True)
for z in OLDS:
    trip(z, False); trip(z, True)
print('RESULT: %d checks, %d failures' % (n, bad)); sys.exit(1 if bad else 0)
