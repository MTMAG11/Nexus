#!/usr/bin/env python3
"""Real Chrome, the real bridge and the real Nexus Desk app, all on throwaway folders, sharing events and schedules.

Needs: macOS, Google Chrome, and a built app (NexusDesk/scripts/build.sh). Chrome runs with a temporary profile that
holds its own native host registration, so the registration your daily Chrome uses is never read or written. The app
is opened on a temporary data folder; only the copy this script started is quit.
Usage: tests/e2e/calendar_sync.py <extracted-package-folder> <screenshot-folder>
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

c = CDP(profile)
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


    def cal(): return get('nx:cal:' + scope) or {}
    def live_events(): return sorted(e['title'] for e in (cal().get('events') or {}).values() if not e.get('deletedAt'))
    def desk_events(): return sorted(e['title'] for e in records('event') if not e.get('deletedAt'))
    def desk_event(title): return next((e for e in records('event') if e['title'] == title and not e.get('deletedAt')), None)
    day = lambda n, hm: time.strftime('%Y-%m-%d', time.localtime(time.time() + n * 86400)) + 'T' + hm

    ping = ask({'type': 'native', 'message': {'type': 'ping'}})
    check('Chrome reaches the test bridge and Desk speaks the current protocol', ping.get('ok') and ping.get('protocols') == {'sync': 4}, ping)

    # 1. made here, before anything is shared
    ev = ask({'type': 'nxCal', 'op': 'saveEvent', 'args': {'event': {'title': 'Swim practice', 'start': day(1, '16:00'), 'end': day(1, '17:30'), 'allDay': False, 'category': 'activity', 'location': 'Pool'}}})
    tt = json.loads(c.ev(s, "JSON.stringify(NexusTimetable.starter({kind:'alternatingDays',name:'E2E year',start:'%s',end:'%s',periods:4}))" % (day(-30, '00:00')[:10], day(120, '00:00')[:10])))
    st = ask({'type': 'nxCal', 'op': 'saveTimetable', 'args': {'timetable': tt}})
    check('an event and a schedule are saved in the extension alone', ev.get('ok') and st.get('ok') and live_events() == ['Swim practice'], (ev, st))
    check('nothing has reached the app, and sharing is off', records('event') == [] and records('timetable') == [] and not cal()['shared']['on'])

    # 2. the link between the two (the one done marks use) comes first; then calendar sharing is its own choice
    ask({'type': 'nxDeskSync', 'action': 'preview'}); ask({'type': 'nxDeskSync', 'action': 'link'}); time.sleep(8); sync()
    check('the link is set up and calendar sharing is still off', status()['linked'] and not cal()['shared']['on'] and records('event') == [], status())
    # preview, then turn on
    pv = ask({'type': 'nxDeskSync', 'action': 'calendarPreview'})
    check('the preview counts what would be added each way and changes nothing', pv.get('ok') and (pv['eventsHere'], pv['schedulesHere'], pv['eventsThere'], pv['schedulesThere']) == (1, 1, 0, 0) and records('event') == [], pv)
    desk_change('event:add:Dentist')
    pv = ask({'type': 'nxDeskSync', 'action': 'calendarPreview'})
    check('a Desk event made earlier is counted', pv.get('ok') and pv['eventsThere'] == 1, pv)
    on = ask({'type': 'nxDeskSync', 'action': 'calendarOn'}); time.sleep(8); sync()
    check('turning it on shares both ways', desk_events() == ['Dentist', 'Swim practice'] and live_events() == ['Dentist', 'Swim practice'], (desk_events(), live_events(), on))
    check('the schedule arrives with its periods and rotation', [t['name'] for t in records('timetable')] == ['E2E year'] and len(records('timetable')[0]['rotationDays']) == 2, records('timetable'))
    swim = desk_event('Swim practice')
    check('what was made here keeps its details in the app', swim and swim['category'] == 'activity' and swim['location'] == 'Pool' and swim['start'] is not None, swim)

    # 3. later edits travel without pressing anything
    ask({'type': 'nxCal', 'op': 'saveEvent', 'args': {'event': {**next(e for e in cal()['events'].values() if e['title'] == 'Swim practice'), 'title': 'Swim practice (new pool)'}}}); time.sleep(12)
    check('an edit here reaches the app by itself', desk_events() == ['Dentist', 'Swim practice (new pool)'], desk_events())
    shot_ok = True

    # 4. the app closed: Desk changes made while apart arrive; extension changes wait
    quit_app()
    ask({'type': 'nxCal', 'op': 'saveEvent', 'args': {'event': {'title': 'Robotics', 'start': day(3, '15:30'), 'end': day(3, '17:00'), 'allDay': False, 'category': 'school'}}}); time.sleep(3); sync()
    stt = status()
    check('with the app closed the change waits and says so', stt['waiting'] >= 1 and stt['status']['state'] == 'waiting', stt)
    desk_change('event:rename:Dentist:Dentist (moved)')
    desk_change('event:move:Dentist (moved):1')
    open_app(); time.sleep(6); sync(2)
    check('both sides agree after reopening', desk_events() == live_events() == ['Dentist (moved)', 'Robotics', 'Swim practice (new pool)'], (desk_events(), live_events()))
    moved = next(e for e in cal()['events'].values() if e['title'] == 'Dentist (moved)')
    check('a move made in the app arrives as the same length at the new time', moved['start'][:10] == day(3, '')[:10] and moved['end'][11:] == '11:00' and moved['start'][11:] == '10:00', moved)

    # 5. deleting
    ask({'type': 'nxCal', 'op': 'removeEvent', 'args': {'id': moved['id']}}); time.sleep(12)
    check('a deletion here removes it in the app too', 'Dentist (moved)' not in desk_events(), desk_events())
    quit_app(); desk_change('event:delete:Robotics'); open_app(); time.sleep(6); sync(2)
    check('a deletion in the app removes it here too', 'Robotics' not in live_events() and 'Swim practice (new pool)' in live_events(), live_events())
    check('nothing else was lost or doubled', len(records('event')) == len({e['id'] for e in records('event')}) and sorted(live_events()) == sorted(desk_events()), (live_events(), desk_events()))

    # 6. another account is refused; turning off stops it
    put({'nx:scope': 'test.schoology.com|999'})
    other = ask({'type': 'nxDeskSync', 'action': 'calendarPreview'})
    check('the linked app refuses a different account', other.get('ok') is False, other)
    put({'nx:scope': scope})
    ask({'type': 'nxDeskSync', 'action': 'calendarOff'})
    ask({'type': 'nxCal', 'op': 'saveEvent', 'args': {'event': {'title': 'Private after off', 'start': day(5, '09:00'), 'end': day(5, '10:00'), 'allDay': False}}}); sync()
    check('after turning off, new events stay here', 'Private after off' in live_events() and 'Private after off' not in desk_events(), (live_events(), desk_events()))
finally:
    quit_app()
    c.close()
    shutil.rmtree(work, ignore_errors=True)
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if results.count(False) else 0)
