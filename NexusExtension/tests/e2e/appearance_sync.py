#!/usr/bin/env python3
"""Real Chrome, the real bridge and the real Nexus Desk app, all on throwaway folders, sharing appearance both ways:
course names and colors, the look, saved themes, the page background, offline edits, reconnection, another account, deletion.

Needs: macOS, Google Chrome, and a built app (NexusDesk/scripts/build.sh). Chrome runs with a temporary profile that
holds its own native host registration, so the registration your daily Chrome uses is never read or written. The app
is opened on a temporary data folder; only the copy this script started is quit.
Usage: tests/e2e/appearance_sync.py <extracted-package-folder> <screenshot-folder>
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

def desk_course(sid):
    return next((c for c in records('course') if sid in (c.get('schoologyIDs') or [])), {})
def desk_prefs():
    r = records('preferences'); return (r[0] if r else {}).get('look') or {}
def desk_presets(): return {p['presetID']: p for p in records('themePreset')}

def desk_edit(change):
    # the app is closed while its data is edited from outside, as in desk_sync.py, so it cannot overwrite the edit from memory
    quit_app(); desk_change(change); open_app(); time.sleep(3)

c = CDP(profile); c.vouch = True
try:
    open_app()
    ext = c.send('Extensions.loadUnpacked', {'path': ext_dir})['id']
    time.sleep(1.5)
    tid = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/popup.html' % ext})['targetId']
    s = c.attach(tid); time.sleep(2)
    def ask(message): return json.loads(c.ev(s, 'chrome.runtime.sendMessage(%s).then(r=>JSON.stringify(r===undefined?null:r))' % json.dumps(message), await_=True))
    def get(key): return json.loads(c.ev(s, 'chrome.storage.local.get(%s).then(r=>JSON.stringify(r[%s]??null))' % (json.dumps(key), json.dumps(key))))
    def put(values): c.ev(s, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(values))
    due = time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + 3 * 86400))
    def item(i, title): return {'schoologyId': i, 'title': title, 'courseId': '7100123456', 'courseName': 'AP Biology', 'due': due, 'url': 'https://test.schoology.com/assignment/' + i, 'seenAt': 1}
    scope = 'test.schoology.com|12345'
    settings = get('nx:settings') or {}
    settings.setdefault('features', {})['desk'] = True
    settings['onboarded'] = True; settings['agreement'] = {'v': 1, 'at': 1}
    put({'nx:settings': settings, 'nx:scope': scope, 'origin': 'https://test.schoology.com',
         'courses': [{'id': '7100123456', 'name': 'AP Biology', 'listed': True}],
         'items': {'9001': item('9001', 'Cell lab')}})
    def course(): return (get('nx:data:' + scope) or {}).get('courses', {}).get('7100123456', {})
    def setcourse(patch): ask({'type': 'nxOp', 'name': 'setCourse', 'args': {'id': '7100123456', 'patch': patch}})
    def sync(times=1):
        for _ in range(times): ask({'type': 'nxDeskSync', 'action': 'now'}); time.sleep(7)
    def status(): return ask({'type': 'nxDeskSync', 'action': 'status'})
    def set_settings(fn):
        st = json.loads(json.dumps(get('nx:settings') or {})); patch = {}
        before = json.loads(json.dumps(st)); fn(st)
        patch = {k: v for k, v in st.items() if v != before.get(k)}
        r = ask({'type': 'nxSettings', 'patch': patch}); time.sleep(0.5); return r

    check('Chrome reaches the test bridge', ask({'type': 'native', 'message': {'type': 'ping'}}).get('protocols') == {'sync': 4})
    ask({'type': 'send', 'ids': ['9001'], 'parserVersion': '1', 'complete': True, 'warnings': []}); time.sleep(7)
    check('the course arrives in the app', bool(desk_course('7100123456')), records('course'))
    ask({'type': 'nxDeskSync', 'action': 'preview'}); ask({'type': 'nxDeskSync', 'action': 'link'}); time.sleep(8); sync()
    check('linked', len(records('syncLink')) == 1, records('syncLink'))

    # 1. extension -> Desk
    setcourse({'nickname': 'Bio', 'color': '#aa5500', 'pinned': True}); sync()
    dc = desk_course('7100123456')
    check('a course name, color and pin made in Chrome reach the app', dc.get('nickname') == 'Bio' and dc.get('colorHex', '').lower() == '#aa5500' and dc.get('pinned') is True, dc)

    # 2. Desk -> extension
    desk_edit('course:7100123456:nickname:Biology'); sync()
    check('a course name made in the app reaches Chrome', course().get('nickname') == 'Biology', course())
    check('the color made in Chrome is untouched by it', (course().get('color') or '').lower() == '#aa5500', course())

    # 3. the look, both ways
    set_settings(lambda st: st.setdefault('overrides', {}).update({'accent': '#118899', 'density': 'compact'})); sync()
    check('the accent and density chosen in Chrome reach the app', (desk_prefs().get('accent') or '').lower() == '#118899' and desk_prefs().get('density') == 'compact', desk_prefs())
    desk_edit('look:accent:#334455'); sync()
    check('an accent chosen in the app reaches Chrome', ((get('nx:settings') or {}).get('overrides') or {}).get('accent', '').lower() == '#334455', (get('nx:settings') or {}).get('overrides'))
    check('and the density stays', ((get('nx:settings') or {}).get('overrides') or {}).get('density') == 'compact')

    # 4. saved themes, edit then delete
    atid = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % ext})['targetId']
    app = c.attach(atid); c.send('Page.enable', session=app); time.sleep(4)
    def theme(name): return json.loads(c.ev(app, 'JSON.stringify(NexusThemes.validate(%s).theme)' % json.dumps({'format': 'nexus-theme', 'version': 2, 'id': 'mine1', 'name': name, 'base': 'light', 'colors': {'accent': '#336699'}, 'skin': 'paper', 'radius': 4})))
    set_settings(lambda st: st.update({'customThemes': [theme('Mine')]})); sync()
    print('chrome themes:', json.dumps((get('nx:settings') or {}).get('customThemes'))[:300])
    check('a saved theme reaches the app', 'mine1' in desk_presets() and desk_presets()['mine1']['name'] == 'Mine' and desk_presets()['mine1'].get('deletedAt') is None, desk_presets())
    set_settings(lambda st: st.update({'customThemes': [theme('Mine renamed')]})); sync()
    check('renaming it in Chrome renames it in the app', desk_presets().get('mine1', {}).get('name') == 'Mine renamed', desk_presets())
    desk_edit('preset:delete:mine1'); sync()
    check('deleting it in the app removes it from Chrome', not any(t.get('id') == 'mine1' for t in (get('nx:settings') or {}).get('customThemes', [])), (get('nx:settings') or {}).get('customThemes'))
    sync()
    check('and it does not come back', not any(t.get('id') == 'mine1' for t in (get('nx:settings') or {}).get('customThemes', [])) and desk_presets().get('mine1', {}).get('deletedAt') is not None or 'mine1' not in desk_presets(), desk_presets())
    check('and the app keeps no record of the deleted theme (the deletion is a stamped value)', 'mine1' not in desk_presets(), desk_presets())

    # 5. the page background travels as a checked picture
    set_settings(lambda st: st.setdefault('themeTweaks', {}).update({'nexus-light': {'background': {'enabled': True, 'kind': 'library', 'media': 'px-ramen', 'animate': True, 'opacity': 0.5}}, 'nexus-dark': {'background': {'enabled': True, 'kind': 'library', 'media': 'px-ramen', 'animate': True, 'opacity': 0.5}}}))
    c.send('Page.navigate', {'url': 'chrome-extension://%s/src/app/app.html' % ext}, app); time.sleep(5)
    sync(2)
    art = desk_prefs().get('backgroundArt') or ''
    check('the page background reaches the app as a picture kept by content', art.startswith('asset:') and len(art) == 30, desk_prefs())

    # 5b. replace, remove, restore, switch themes, change while the app is closed
    def bg(media):
        b = {'enabled': True, 'kind': 'library', 'media': media, 'animate': True, 'opacity': 0.5} if media else {'enabled': False}
        set_settings(lambda st: st.setdefault('themeTweaks', {}).update({'nexus-light': {'background': b}, 'nexus-dark': {'background': b}}))
        c.send('Page.navigate', {'url': 'chrome-extension://%s/src/app/app.html' % ext}, app); time.sleep(5)
    def art(): return desk_prefs().get('backgroundArt')
    first = art()
    bg('px-aurora'); sync(2)
    second = art()
    check('replacing the background replaces it in the app (never refused as an equal stamp)', second and second != first, (first, second))
    bg(None); sync(2)
    check('removing the background removes it in the app', art() is None, desk_prefs())
    bg('px-ramen'); sync(2)
    check('and putting the first one back restores it', art() == first, (art(), first))
    set_settings(lambda st: st.update({'themeId': 'paper'}))
    set_settings(lambda st: st.setdefault('themeTweaks', {}).update({'paper': {'background': {'enabled': True, 'kind': 'library', 'media': 'px-aurora', 'animate': True}}}))
    c.send('Page.navigate', {'url': 'chrome-extension://%s/src/app/app.html' % ext}, app); time.sleep(5); sync(2)
    check('switching to a theme with a different background changes it in the app', art() == second, (art(), second))
    set_settings(lambda st: st.update({'themeId': 'nexus-light'})); c.send('Page.navigate', {'url': 'chrome-extension://%s/src/app/app.html' % ext}, app); time.sleep(5); sync(2)
    check('and switching back changes it back', art() == first, (art(), first))
    quit_app()
    bg('px-aurora'); sync(1)
    open_app(); time.sleep(6); sync(2)
    check('a background changed while the app was closed arrives after reconnecting', art() == second, (art(), second))
    bg(None); sync(2)

    # 6. offline: the app closed, edits on both sides, then reconnection (the newer edit wins on both)
    quit_app()
    setcourse({'nickname': 'Chrome-offline'}); time.sleep(1.2)
    sync()
    st = status()
    check('with the app closed the change waits', st['waiting'] >= 1, st)
    time.sleep(1.2); desk_change('course:7100123456:nickname:Desk-offline')     # made later, while the app is closed
    open_app(); time.sleep(6); sync(2)
    check('after reconnection the later edit wins on both sides', desk_course('7100123456').get('nickname') == 'Desk-offline' and course().get('nickname') == 'Desk-offline', (desk_course('7100123456').get('nickname'), course().get('nickname')))
    quit_app()
    desk_change('course:7100123456:nickname:Desk-first'); time.sleep(1.2)
    setcourse({'nickname': 'Chrome-later'})
    open_app(); time.sleep(6); sync(2)
    check('and when Chrome edited last, Chrome wins on both sides', desk_course('7100123456').get('nickname') == 'Chrome-later' and course().get('nickname') == 'Chrome-later', (desk_course('7100123456').get('nickname'), course().get('nickname')))
    check('nothing is left waiting', status()['waiting'] == 0, status())

    # 7. another account: nothing crosses in either direction
    before = dict(desk_course('7100123456')); before_look = dict(desk_prefs()); art_before = desk_prefs().get('backgroundArt')
    put({'nx:scope': 'test.schoology.com|999', 'nx:data:test.schoology.com|999': None})
    other = ask({'type': 'nxDeskSync', 'action': 'now'})
    ask({'type': 'nxOp', 'name': 'setCourse', 'args': {'id': '7100123456', 'patch': {'nickname': 'Intruder'}}})
    sync()
    check('nothing from another account reached the app', desk_course('7100123456').get('nickname') == before.get('nickname') and desk_prefs().get('backgroundArt') == art_before, (desk_course('7100123456'), desk_prefs()))
    desk_edit('course:7100123456:nickname:From-Desk-meanwhile'); sync()
    other_data = get('nx:data:test.schoology.com|999') or {}
    check('and nothing from the app reached the other account', (other_data.get('courses') or {}).get('7100123456', {}).get('nickname') != 'From-Desk-meanwhile', other_data.get('courses'))
    c.vouched(ext, scope); put({'nx:scope': scope}); sync(2)
    check('the first account carries on, nothing lost', course().get('nickname') == 'From-Desk-meanwhile' and (course().get('color') or '').lower() == '#aa5500', course())
    check('the app kept the course unchanged by the intruder', desk_course('7100123456').get('nickname') == 'From-Desk-meanwhile', desk_course('7100123456'))

    # 8. grades: withdrawing consent never depends on an ordinary exchange, and survives an unreachable app
    def held(): return os.path.exists(home + '/Grades/grades.json')
    def pending(): return get('nx:deskGradesClear')
    def bridge(down):
        # The link is made to fail inside the extension's own worker (the service worker is woken first by a message).
        ask({'type': 'nxDeskSync', 'action': 'status'})
        sw = next(t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url'])
        c.ev(c.attach(sw['targetId']), "(()=>{ if (!self.__nat) self.__nat = chrome.runtime.sendNativeMessage; chrome.runtime.sendNativeMessage = %s ? () => { throw new Error('down'); } : self.__nat; return 1; })()" % ('true' if down else 'false'))
    set_settings(lambda st: st.setdefault('deskShare', {}).update({'grades': True})); sync(2)
    check('with sharing on, the grades reach the app', held(), os.listdir(home))
    bridge(True)
    set_settings(lambda st: st.setdefault('deskShare', {}).update({'grades': False})); time.sleep(3)
    check('withdrawn while Desk cannot be reached: the request is kept durably, the record of what was sent moves into it', bool(pending()) and get('nx:deskGradesSent') is None, (pending(), get('nx:deskGradesSent')))
    check('and the grades are still there, as nothing could be delivered', held())
    set_settings(lambda st: st.setdefault('deskShare', {}).update({'grades': True})); time.sleep(3)
    check('turning sharing back on while undelivered never uploads over the withdrawal', bool(pending()) and get('nx:deskGradesSent') is None, (pending(), get('nx:deskGradesSent')))
    set_settings(lambda st: st.setdefault('deskShare', {}).update({'grades': False})); time.sleep(2)
    bridge(False); sync(2)
    check('once Desk can be reached the withdrawal is delivered and the grades are gone', not held() and not pending(), (held(), pending()))
    set_settings(lambda st: st.setdefault('deskShare', {}).update({'grades': True})); sync(2)
    check('sharing turned on again sends them again', held())
    bridge(True)
    ask({'type': 'nxSettings', 'reset': True}); time.sleep(3)
    check('resetting the settings while Desk cannot be reached queues the withdrawal', bool(pending()), pending())
    bridge(False); sync(2)
    check('and it is delivered later: the grades are gone and stay gone', not held() and not pending(), (held(), pending()))
    set_settings(lambda st: (st.setdefault('features', {}).update({'desk': True}), st.setdefault('deskShare', {}).update({'grades': True}))); sync(2)
    check('sharing on once more', held())
    quit_app()
    set_settings(lambda st: st.setdefault('deskShare', {}).update({'grades': False})); time.sleep(3)
    check('withdrawn while the app is closed: the bridge takes the request, nothing left to retry', not pending() and get('nx:deskGradesSent') is None, (pending(), get('nx:deskGradesSent')))
    open_app(); time.sleep(5); sync(1)
    check('and the app erases them when it opens', not held(), os.listdir(home))
    set_settings(lambda st: st.setdefault('deskShare', {}).update({'grades': True})); sync(2)
    check('sharing on again', held())
    bridge(True)
    ask({'type': 'nxDeskSync', 'action': 'off'}); time.sleep(3)
    check('unlinking while Desk cannot be reached queues the withdrawal', bool(pending()), pending())
    bridge(False); ask({'type': 'nxDeskSync', 'action': 'now'}); time.sleep(8)
    check('and the grades do not come back after it', not held() and not pending(), (held(), pending()))
    quit_app()
finally:
    quit_app()
    c.close()
    shutil.rmtree(work, ignore_errors=True)
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if results.count(False) else 0)
