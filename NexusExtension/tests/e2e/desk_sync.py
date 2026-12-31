#!/usr/bin/env python3
"""Real Chrome, the real bridge and the real Nexus Desk app, all on throwaway folders, sharing done marks.

Needs: macOS, Google Chrome, and a built app (NexusDesk/scripts/build.sh). Chrome runs with a temporary profile that
holds its own native host registration, so the registration your daily Chrome uses is never read or written. The app
is opened on a temporary data folder; only the copy this script started is quit.
Usage: tests/e2e/desk_sync.py <extracted-package-folder> <screenshot-folder>
"""
import sys, os, json, time, shutil, subprocess, tempfile, sqlite3, signal, urllib.parse
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '../../..'))
APP = REPO + '/NexusDesk/build/DerivedData/Build/Products/Release/Nexus Desk.app'
BINARY = APP + '/Contents/MacOS/Nexus Desk'
BRIDGE = APP + '/Contents/Helpers/nexus-bridge'
PACKAGE, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
work = tempfile.mkdtemp(prefix='nexus-e2e-')
home, profile, ext_dir = work + '/desk', work + '/profile', work + '/extension'
os.makedirs(home); os.makedirs(profile + '/NativeMessagingHosts')
results = []
def check(name, ok, detail=''):
    results.append(bool(ok)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)

# The same extension, with the Desk permission already granted (headless Chrome cannot show the prompt).
shutil.copytree(PACKAGE, ext_dir)
manifest = json.load(open(ext_dir + '/manifest.json'))
manifest['permissions'].append('nativeMessaging')
manifest['optional_permissions'].remove('nativeMessaging')
json.dump(manifest, open(ext_dir + '/manifest.json', 'w'))
wrapper = work + '/bridge.sh'
open(wrapper, 'w').write('#!/bin/sh\nNEXUSDESK_HOME="%s" exec "%s" "$@"\n' % (home, BRIDGE))
os.chmod(wrapper, 0o755)
json.dump({'name': 'com.nexusdesk.bridge', 'description': 'test', 'path': wrapper, 'type': 'stdio',
           'allowed_origins': ['chrome-extension://dnbacdgjknkfkiokddeebkfkaeeblbdd/']},
          open(profile + '/NativeMessagingHosts/com.nexusdesk.bridge.json', 'w'))

def app_pids():
    r = subprocess.run(['pgrep', '-f', BINARY], capture_output=True, text=True)
    return [int(x) for x in r.stdout.split()]
if app_pids():
    sys.exit('A test copy of Nexus Desk from this folder is already running. Quit it first.')
def open_app():
    subprocess.run(['open', '-n', '-g', '--env', 'NEXUSDESK_HOME=' + home, APP], check=True)
    for _ in range(60):
        if app_pids() and os.path.exists(home + '/nexus.sqlite'): break
        time.sleep(0.5)
    time.sleep(2)
def quit_app():
    for pid in app_pids(): os.kill(pid, signal.SIGTERM)
    for _ in range(40):
        if not app_pids(): return
        time.sleep(0.25)

def records(kind):
    db = sqlite3.connect('file:%s/nexus.sqlite?mode=ro' % home, uri=True)
    try: return [json.loads(r[0]) for r in db.execute('SELECT json FROM records WHERE kind=?', (kind,))]
    finally: db.close()
def desk_done(): return sorted(a['schoologyID'] for a in records('assignment') if a.get('completedAt') is not None)
def desk_change(change):
    env = dict(os.environ, NEXUS_E2E_HOME=home, NEXUS_E2E_CHANGE=change)
    r = subprocess.run(['swift', 'test', '--filter', 'testEndToEndDeskChange'], cwd=REPO + '/Shared', env=env, capture_output=True, text=True)
    if r.returncode or 'Executed 1 test' not in r.stdout + r.stderr: print(r.stdout[-2000:], r.stderr[-2000:]); raise SystemExit('the Desk change did not run')

c = CDP(profile); c.vouch = True
try:
    open_app()
    check('the test app opens on its own empty data', records('assignment') == [])
    ext = c.send('Extensions.loadUnpacked', {'path': ext_dir})['id']
    time.sleep(1.5)
    tid = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/popup.html' % ext})['targetId']
    s = c.attach(tid); time.sleep(2)
    def ask(message): return json.loads(c.ev(s, 'chrome.runtime.sendMessage(%s).then(r=>JSON.stringify(r===undefined?null:r))' % json.dumps(message), await_=True))
    def get(key): return json.loads(c.ev(s, 'chrome.storage.local.get(%s).then(r=>JSON.stringify(r[%s]??null))' % (json.dumps(key), json.dumps(key))))
    def put(values): c.ev(s, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(values))
    due = time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + 3 * 86400))
    def item(i, title): return {'schoologyId': i, 'title': title, 'courseId': '101', 'courseName': 'AP Biology', 'due': due, 'url': 'https://test.schoology.com/assignment/' + i, 'seenAt': 1}
    scope = 'test.schoology.com|12345'
    settings = get('nx:settings') or {}
    settings.setdefault('features', {})['desk'] = True
    settings['onboarded'] = True; settings['agreement'] = {'v': 1, 'at': 1}
    put({'nx:settings': settings, 'nx:scope': scope, 'origin': 'https://test.schoology.com',
         'courses': [{'id': '101', 'name': 'AP Biology', 'listed': True}],
         'items': {i: item(i, t) for i, t in [('9001', 'Cell lab'), ('9002', 'Essay draft'), ('9003', 'Problem set')]}})
    def done(): return sorted((get('nx:data:' + scope) or {}).get('completed', {}))
    def tick(i, value): ask({'type': 'nxOp', 'name': 'toggleComplete', 'args': {'id': i, 'done': value}})
    def sync(times=1):
        for _ in range(times): ask({'type': 'nxDeskSync', 'action': 'now'}); time.sleep(7)
    def status(): return ask({'type': 'nxDeskSync', 'action': 'status'})

    atid = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % ext})['targetId']
    app = c.attach(atid); c.send('Page.enable', session=app); time.sleep(2)
    FIND = "const find=(R,t)=>{for(const e of R.querySelectorAll('button,[role=tab]'))if(e.textContent.trim()===t)return e;for(const e of R.querySelectorAll('*'))if(e.shadowRoot){const f=find(e.shadowRoot,t);if(f)return f}return null};"
    def click(label):
        ok = c.ev(app, "(()=>{%sconst b=find(document,%s);if(!b)return false;b.click();return true})()" % (FIND, json.dumps(label)))
        time.sleep(1.5); return ok
    def card(): return c.ev(app, "(()=>{const find=(R)=>{const e=R.querySelector('.donesync');if(e)return e;for(const x of R.querySelectorAll('*'))if(x.shadowRoot){const f=find(x.shadowRoot);if(f)return f}return null};const e=find(document);if(!e)return '';e.scrollIntoView({block:'center'});return e.innerText})()")
    def shot(name):
        card(); c.send('Page.bringToFront', session=app); time.sleep(0.5); c.shot(app, OUT + '/' + name)
    def settings_screen():
        route = '#settings?' + urllib.parse.quote(json.dumps({'tab': 'desk'}))
        c.send('Page.navigate', {'url': 'about:blank'}, app); time.sleep(0.3)
        c.send('Page.navigate', {'url': 'chrome-extension://%s/src/app/app.html%s' % (ext, route)}, app); time.sleep(2.5)

    ping = ask({'type': 'native', 'message': {'type': 'ping'}})
    check('Chrome reaches the test bridge', ping.get('ok') and ping.get('protocols') == {'sync': 4}, ping)
    sent = ask({'type': 'send', 'ids': ['9001', '9002', '9003'], 'parserVersion': '1', 'complete': True, 'warnings': []})
    time.sleep(7)
    check('assignments arrive in the app', len(records('assignment')) == 3, (sent, records('assignment')))
    tick('9001', True)
    settings_screen()
    check('the settings screen offers one Connect button', 'Connect to Nexus Desk' in card() and 'Connect' in card() and 'Set up sync' not in card() and 'Turn on' not in card(), card())
    shot('1-off.png')
    click('Connect'); time.sleep(14); sync()
    check('connecting links the app and marks the work there', len(records('syncLink')) == 1 and desk_done() == ['9001'], (records('syncLink'), desk_done()))
    check('the extension says it is in sync', status()['status']['state'] == 'ok', status())
    tick('9002', True); time.sleep(12)
    check('a tick reaches the app without pressing anything', desk_done() == ['9001', '9002'], desk_done())

    quit_app()
    tick('9003', True); time.sleep(3); sync()
    st = status()
    check('with the app closed the change waits', st['waiting'] == 1 and st['status']['state'] == 'waiting', st)
    desk_change('9001:open')                      # unticked in Desk while the two were apart
    sync()
    check('an untick made in the closed app arrives', done() == ['9002', '9003'], done())
    open_app(); time.sleep(6); sync(2)
    check('both sides agree after reopening', desk_done() == ['9002', '9003'] and done() == ['9002', '9003'], (desk_done(), done()))
    check('nothing is left waiting', status()['waiting'] == 0, status())

    # Another student signs in: nothing crosses over.
    put({'nx:scope': 'test.schoology.com|999'})
    other = ask({'type': 'nxDeskSync', 'action': 'preview'})
    check('the linked app refuses another account', other.get('code') == 'other-account', other)
    put({'pending': {}})      # a real account switch clears what was on its way
    refused = ask({'type': 'send', 'ids': ['9001'], 'parserVersion': '1', 'complete': True, 'warnings': []})
    check('and refuses its assignments', refused.get('ok') is False and 'different' in (refused.get('error') or ''), refused)
    c.vouched(ext, scope); put({'nx:scope': scope}); sync()
    check('the first account carries on unchanged', done() == ['9002', '9003'] and desk_done() == ['9002', '9003'], (done(), desk_done()))
    check('no record was lost or doubled', len(records('assignment')) == 3, len(records('assignment')))

    quit_app()
    tick('9001', True); sync()
    settings_screen()
    check('the screen says what is waiting', 'Waiting for Nexus Desk: 1 change' in card(), card())
    shot('3-waiting.png')
    open_app(); time.sleep(6); sync(2)
    settings_screen()
    check('and then that it is in sync', 'in sync. Checked' in card(), card())
    shot('4-in-sync.png')
    check('the last change reached the app', desk_done() == ['9001', '9002', '9003'], desk_done())

    # Grades consent: an earlier yes must not survive a reconnect with the box unchecked, and nothing is sent before the choice is applied.
    def set_grades(on):
        st = get('nx:settings') or {}
        st.setdefault('deskShare', {})['grades'] = on
        put({'nx:settings': st})
    def grades_on(): return ((get('nx:settings') or {}).get('deskShare') or {}).get('grades')
    def box(checked):
        return c.ev(app, "(()=>{const find=(R)=>{const e=R.querySelector('.donesync input[type=checkbox]');if(e)return e;for(const x of R.querySelectorAll('*'))if(x.shadowRoot){const f=find(x.shadowRoot);if(f)return f}return null};const e=find(document);if(!e)return null;if(%s!==null)e.checked=%s;return e.checked})()" % (json.dumps(checked), json.dumps(checked)))
    ask({'type': 'nxDeskSync', 'action': 'off'}); time.sleep(3)
    set_grades(True)
    put({'nx:deskGradesSent': {'scope': scope, 'digest': 'x', 'at': 1}})
    settings_screen()
    check('after disconnecting, the grades box shows the earlier yes', box(None) is True, box(None))
    box(False)
    click('Connect'); time.sleep(14)
    check('reconnecting with the box unchecked turns grade sharing off', grades_on() is False, grades_on())
    check('and what was shared is withdrawn, not kept', get('nx:deskGradesSent') is None and get('nx:deskGradesClear') is None, (get('nx:deskGradesSent'), get('nx:deskGradesClear')))
    check('the account is connected again', status().get('linked') is True, status())

    # Erasing everything: the withdrawal of shared grades is stored, scheduled, and delivered as soon as the app can be reached.
    set_grades(True)
    put({'nx:deskGradesSent': {'scope': scope, 'digest': 'x', 'at': 1}})
    quit_app()
    erased = ask({'type': 'nxEraseAll'})
    alarm = c.ev(s, "chrome.alarms.get('nexus-grades').then(a=>JSON.stringify(a?{period:a.periodInMinutes}:null))", await_=True)
    waits = [os.path.join(d, 'clear') for d, _, names in os.walk(home) if 'clear' in names]      # the bridge writes it down for the app, or the extension keeps it and tries again
    check('erasing with the app closed keeps the withdrawal until the app can hear it', erased.get('withdrawing') is True and (bool(waits) or (get('nx:deskGradesClear') and alarm != 'null')), (erased, waits, get('nx:deskGradesClear'), alarm))
    open_app(); time.sleep(4)
    c.ev(s, "chrome.alarms.create('nexus-grades',{when:Date.now()+500}).then(()=>1)", await_=True); time.sleep(8)
    check('and the app takes it when it opens', get('nx:deskGradesClear') is None and not [w for w in waits if os.path.exists(w)], (get('nx:deskGradesClear'), waits))
    put({'nx:deskGradesSent': {'scope': scope, 'digest': 'x', 'at': 1}})
    again = ask({'type': 'nxEraseAll'})
    time.sleep(6)
    check('erasing with the app open delivers it at once', again.get('withdrawing') is True and get('nx:deskGradesClear') is None, (again, get('nx:deskGradesClear')))
finally:
    quit_app()
    c.close()
    shutil.rmtree(work, ignore_errors=True)
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if results.count(False) else 0)
