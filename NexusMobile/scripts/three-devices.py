#!/usr/bin/env python3
"""The whole chain: real Chrome with the extension, the real Nexus Desk app and Nexus Mobile in a simulator, sharing one invented student.
Everything lives in throwaway folders (/tmp/nexus-three and a temporary Chrome profile with its own bridge registration). Your Chrome, its extension
and your Nexus Desk data are never read or written. Needs a Debug build of Desk and a test build of Mobile (scripts/sim-test.sh makes that).
Usage: python3 -I NexusMobile/scripts/three-devices.py ["<simulator>"]
"""
import sys, os, json, time, shutil, subprocess, tempfile, sqlite3, signal
sys.dont_write_bytecode = True
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../..'))
sys.path.insert(0, REPO + '/NexusExtension/tests/e2e')
from cdp import CDP
PHONE = sys.argv[1] if len(sys.argv) > 1 else 'iPhone 18 Pro'
APP = REPO + '/NexusDesk/build/DerivedData/Build/Products/Debug/Nexus Desk Dev.app'
ROOT = '/tmp/nexus-three'; shutil.rmtree(ROOT, ignore_errors=True)
home, folder, profile, ext_dir = ROOT + '/desk', ROOT + '/folder', ROOT + '/profile', ROOT + '/extension'
for d in (home, folder, profile + '/NativeMessagingHosts'): os.makedirs(d)
results = []
def check(name, ok, detail=''):
    results.append(bool(ok)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)[:400]), flush=True)
def until(f, seconds=40):
    end = time.time() + seconds
    while time.time() < end:
        try:
            if f(): return True
        except (OSError, sqlite3.Error): pass
        time.sleep(1)
    return False

os.makedirs(ext_dir)
for n in ('src', 'icons'): shutil.copytree(REPO + '/NexusExtension/' + n, ext_dir + '/' + n)
m = json.load(open(REPO + '/NexusExtension/manifest.json')); m['permissions'].append('nativeMessaging'); m['optional_permissions'].remove('nativeMessaging')
json.dump(m, open(ext_dir + '/manifest.json', 'w'))
wrapper = ROOT + '/bridge.sh'; open(wrapper, 'w').write('#!/bin/sh\nNEXUSDESK_HOME="%s" exec "%s/Contents/Helpers/nexus-bridge" "$@"\n' % (home, APP)); os.chmod(wrapper, 0o755)
json.dump({'name': 'com.nexusdesk.bridge', 'description': 'test', 'path': wrapper, 'type': 'stdio', 'allowed_origins': ['chrome-extension://dnbacdgjknkfkiokddeebkfkaeeblbdd/']}, open(profile + '/NativeMessagingHosts/com.nexusdesk.bridge.json', 'w'))

def records(kind):
    db = sqlite3.connect('file:%s/nexus.sqlite?mode=ro' % home, uri=True)
    try: return [json.loads(r[0]) for r in db.execute('SELECT json FROM records WHERE kind=?', (kind,))]
    finally: db.close()
def done(): return sorted(a['title'] for a in records('assignment') if a.get('completedAt') is not None)
def phone(test):
    env = dict(os.environ, LABEL='three-' + test, NOBUILD='1', LIMIT='480')     # room for XCTest's minute of waiting
    r = subprocess.run([REPO + '/NexusMobile/scripts/sim-test.sh', 'only', 'TrioTests/' + test], env=env, capture_output=True, text=True); print(r.stdout[-900:]); return r.returncode == 0

desk = None
def open_desk():
    global desk
    env = dict(os.environ, NEXUSDESK_HOME=home, NEXUSDESK_SYNC=folder, NEXUSDESK_SYNCGRADES='1')
    desk = subprocess.Popen([APP + '/Contents/MacOS/Nexus Desk Dev', '-ApplePersistenceIgnoreState', 'YES'], env=env, stdout=open(ROOT + '/desk.log', 'a'), stderr=subprocess.STDOUT)
c = CDP(profile)
try:
    open_desk(); check('Desk opens on empty data', until(lambda: os.path.exists(home + '/nexus.sqlite')))
    ext = c.send('Extensions.loadUnpacked', {'path': ext_dir})['id']; time.sleep(1.5)
    s = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/popup.html' % ext})['targetId']); time.sleep(2)
    def ask(message): return json.loads(c.ev(s, 'chrome.runtime.sendMessage(%s).then(r=>JSON.stringify(r===undefined?null:r))' % json.dumps(message)))
    def get(key): return json.loads(c.ev(s, 'chrome.storage.local.get(%s).then(r=>JSON.stringify(r[%s]??null))' % (json.dumps(key), json.dumps(key))))
    def put(values): c.ev(s, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(values))
    def sync(): ask({'type': 'nxDeskSync', 'action': 'now'}); time.sleep(6)
    def settings(patch): return ask({'type': 'nxSettings', 'patch': patch})
    scope, now = 'demo.schoology.com|1', int(time.time() * 1000)
    due = time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + 3 * 86400))
    def item(i, title): return {'schoologyId': i, 'title': title, 'courseId': '7101', 'courseName': 'AP Biology', 'due': due, 'url': 'https://demo.schoology.com/assignment/' + i, 'seenAt': 1}
    st = get('nx:settings') or {}; st.setdefault('features', {})['desk'] = True; st['onboarded'] = True; st['agreement'] = {'v': 1, 'at': 1}
    put({'nx:settings': st, 'nx:scope': scope, 'origin': 'https://demo.schoology.com', 'courses': [{'id': '7101', 'name': 'AP Biology', 'listed': True}],
         'items': {i: item(i, t) for i, t in [('9001', 'Cell lab'), ('9002', 'Essay draft'), ('9003', 'Problem set')]}})
    ask({'type': 'send', 'ids': ['9001', '9002', '9003'], 'parserVersion': '1', 'complete': True, 'warnings': []})
    check('schoolwork goes from Chrome to Desk', until(lambda: len(records('assignment')) == 3), records('assignment'))
    ask({'type': 'nxDeskSync', 'action': 'preview'}); ask({'type': 'nxDeskSync', 'action': 'link'}); check('they are linked', until(lambda: len(records('syncLink')) == 1))
    ask({'type': 'nxOp', 'name': 'setCourse', 'args': {'id': '7101', 'patch': {'nickname': 'Bio', 'color': '#aa5500'}}}); ask({'type': 'nxOp', 'name': 'toggleComplete', 'args': {'id': '9001', 'done': True}})
    d = get('nx:data:' + scope); d['gradeHistory'] = [{'c': '7101', 'p': 'S1', 'pct': 88, 'l': 'B+', 'at': now - 86400000, 'src': 'schoology'}, {'c': '7101', 'p': 'S1', 'pct': 91, 'l': 'A-', 'at': now - 1000, 'src': 'schoology'}]
    put({'nx:data:' + scope: d}); settings({'deskShare': {'grades': True}}); sync(); sync()
    check('marks, looks and shared grades reach Desk', until(lambda: done() == ['Cell lab'] and records('course')[0].get('nickname') == 'Bio' and os.path.exists(home + '/Grades/grades.json')), (done(), records('course'), os.listdir(home)))

    # Desk was started before there was an account, so it is opened again to begin sharing with other devices.
    desk.terminate(); desk.wait(20); open_desk()
    check('Desk writes its sealed file and a code', until(lambda: os.path.exists(folder + '-code') and any(n.startswith('desk') or 'desk' in n for n in os.listdir(folder))), os.listdir(folder))
    check('nothing readable is in the folder', all(t not in open(folder + '/' + n, 'rb').read() for n in os.listdir(folder) for t in (b'Essay', b'Bio', b'demo.schoology')))
    time.sleep(12)
    check('the phone joins, sees it all, ticks one and adds a task', phone('testJoin'))
    check('the phone\'s mark and task reach Desk', until(lambda: done() == ['Cell lab', 'Essay draft'] and any(t['title'] == 'Made on the phone' for t in records('task'))), (done(), [t['title'] for t in records('task')]))
    sync(); sync(); have = sorted((get('nx:data:' + scope) or {}).get('completed', {}))
    check('and the mark goes on to Chrome', have == ['9001', '9002'], have)
    check('the student\'s own task does not', 'Made on the phone' not in json.dumps(get('nx:data:' + scope)))

    ask({'type': 'nxOp', 'name': 'setCourse', 'args': {'id': '7101', 'patch': {'nickname': 'Biology again'}}}); settings({'deskShare': {'grades': False}}); sync()
    check('withdrawn in Chrome, grades leave Desk', until(lambda: not os.path.exists(home + '/Grades/grades.json') and records('course')[0].get('nickname') == 'Biology again'), records('course'))
    time.sleep(14)
    check('and leave the phone; the new course name arrives', phone('testAfterWithdrawal'))

    # Pictures, the theme, the calendar, and a mark taken back, all while the phone is closed. Then the phone changes the same things.
    at = lambda h: time.strftime('%Y-%m-%dT%H:%M', time.localtime(time.time() + h * 3600))
    def events(): return sorted(e['title'] for e in records('event') if not e.get('deletedAt'))
    def chrome_events(): return sorted(e['title'] for e in (get('nx:cal:' + scope) or {}).get('events', {}).values() if not e.get('deletedAt'))
    settings({'themeId': 'paper'}); r = ask({'type': 'nxCover', 'id': '7101', 'change': {'kind': 'library', 'id': 'px-snow-fox'}}); check('a picture is chosen in Chrome', r.get('ok'), r)
    ask({'type': 'nxOp', 'name': 'toggleComplete', 'args': {'id': '9002', 'done': False}}); ask({'type': 'nxDeskSync', 'action': 'calendarOn'})
    r = ask({'type': 'nxCal', 'op': 'saveEvent', 'args': {'event': {'title': 'Swim practice', 'start': at(1), 'end': at(2), 'allDay': False, 'category': 'activity'}}}); check('an event is made in Chrome', r.get('ok'), r); sync(); sync()
    check('picture, event and the mark taken back reach Desk', until(lambda: done() == ['Cell lab'] and events() == ['Swim practice'] and records('course')[0].get('cover') == 'lib:px-snow-fox'), (done(), events(), records('course')[0].get('cover')))
    time.sleep(14); check('and the phone, which changes them all', phone('testLater'))
    check('its changes reach Desk', until(lambda: events() == ['Study group', 'Swim practice'] and records('course')[0].get('nickname') == 'Life' and records('course')[0].get('cover') == 'lib:px-aurora'), (events(), records('course')[0]))
    sync(); sync(); d = get('nx:data:' + scope); look = d['courses'].get('7101', {})
    check('and Chrome', look.get('nickname') == 'Life' and look.get('cover') == 'lib:px-aurora' and chrome_events() == ['Study group', 'Swim practice'], (look, chrome_events()))
    check('and the theme', (get('nx:settings') or {}).get('themeId') == 'nexus-dark', (get('nx:settings') or {}).get('themeId')); check('the mark stays taken back', sorted(d.get('completed', {})) == ['9001'], d.get('completed'))
    kept = get('nx:data:' + scope).get('gradeHistory', []); check('Chrome keeps its own recorded history', len(kept) == 2, kept)
    check('nothing was doubled', len(records('assignment')) == 3 and len(records('course')) == 1, (len(records('assignment')), len(records('course'))))
finally:
    if desk: desk.terminate()
    c.close(); shutil.rmtree(ROOT, ignore_errors=True)
print('RESULT: %d checks, %d failures' % (len(results), results.count(False))); sys.exit(1 if results.count(False) else 0)
