#!/usr/bin/env python3
"""From a beta to the Chrome Web Store's copy, as store/migration.md tells a tester to do it: two extensions with two IDs in one Chrome. The beta saves a
complete backup, the store's copy takes it in, every value is compared, both stand beside each other, the beta is switched off and then removed.
Usage: tests/e2e/migrate.py <beta-package.zip> <store-package.zip> <screenshot-folder>      (invented data, temporary profile)"""
import json, os, struct, sys, tempfile, time, base64, zipfile
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, '..', 'perf')]
from cdp import CDP
import synth
BETA, STORE, OUT = sys.argv[1:4]; os.makedirs(OUT, exist_ok=True); PORT = int(os.environ.get('NEXUS_E2E_PORT', 8443)); BASE = 'https://test.schoology.com:%d' % PORT
results = []
def check(name, got, want=True):
    ok = got == want; results.append(ok); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %s, want %s' % (str(got)[:700], str(want)[:700])), flush=True)
def until(f, cap=20):
    end = time.time() + cap
    while time.time() < end:
        try:
            if f(): return True
        except (RuntimeError, TypeError, KeyError): pass
        time.sleep(.25)
    return False
# Every value that was there is there, unchanged. What a restore adds beside it is only the default of a field that was never filled in.
def holds(a, b): return all(k in b and holds(v, b[k]) for k, v in a.items()) if isinstance(a, dict) and isinstance(b, dict) else len(a) == len(b) and all(map(holds, a, b)) if isinstance(a, list) and isinstance(b, list) else a == b and type(a) is type(b)
work = tempfile.mkdtemp(); folder = {}
for n, z in (('beta', BETA), ('store', STORE)): folder[n] = os.path.join(work, n); zipfile.ZipFile(z).extractall(folder[n])
m = json.load(open(folder['store'] + '/manifest.json'))
check('the store\'s copy has the public name, no key and nothing that only testers need', [m['name'], 'key' in m, 'nativeMessaging' in json.dumps(m), 'localhost' in json.dumps(m), json.dumps(m).count('workers.dev'), 'https://nexus-api.nexusdesk-dev.workers.dev' in json.dumps(m)], ['Nexus for School', False, False, False, 1, True])
SCOPE = 'test.schoology.com:%d|12345' % PORT; DAY = 86400000; now = int(time.time() * 1000)
HISTORY = [{'c': str(7101 + i % 5), 'p': '' if i % 3 else 'Semester 1', 'l': 'AB'[i % 2] + ('+' if i % 4 == 0 else ''), 'pct': round(80 + (i * 7 % 19) + .25, 2) if i % 5 else None, 'at': now - (400 - i) * DAY + i, 'src': 'schoology' if i % 7 else 'entered'} for i in range(300)]
f = lambda d, t: b'\x21\xf9\x04\x00' + struct.pack('<H', t) + b'\x00\x00\x2c' + struct.pack('<HHHHB', 0, 0, 1, 1, 0) + b'\x02\x02' + d + b'\x00'
GIF = 'data:image/gif;base64,' + base64.b64encode(b'GIF89a' + struct.pack('<HHBBB', 1, 1, 0x80, 0, 0) + bytes([255, 0, 0, 0, 0, 255]) + b'\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00' + f(b'\x44\x01', 7) + f(b'\x4c\x01', 11) + b'\x3b').decode()
PNG = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg=='
srv = synth.Site(synth.build(courses=5, top=3, depth=1, per_folder=3), port=PORT, latency=.02, jitter=0); c = CDP(tempfile.mkdtemp())
try:
    # ---- a tester's beta, in use for a year
    beta = c.send('Extensions.loadUnpacked', {'path': folder['beta']})['id']; sw = c.worker(beta); time.sleep(1.5)
    put = lambda s, v: c.ev(s, 'chrome.storage.local.set(%s).then(()=>1)' % json.dumps(v)); every = lambda s: json.loads(c.ev(s, 'chrome.storage.local.get(null).then((r)=>JSON.stringify(r))'))
    data = {'v': 1, 'notes': {'a:9001': {'text': 'bring goggles', 'at': 5}, 'c:7101': {'text': 'ask about the lab', 'at': 6}}, 'bookmarks': [{'id': 'b1', 'key': '', 'title': 'Syllabus', 'url': BASE + '/course/7101/materials', 'courseId': '7101', 'label': '', 'at': 1}],
            'completed': {'9001': 123, '9002': 456}, 'starred': {'9001': 5}, 'courses': {'7101': {'nickname': 'Bio', 'color': '#b91c1c', 'icon': '🧬', 'pinned': True, 'order': 0, 'cover': 'asset:abcdef0123456789abcdef01'}, '7102': {'order': 1, 'cover': 'lib:lighthouse-ink'}},
            'official': {'7101': 91.5}, 'gradeHistory': HISTORY, 'gradeConfig': {}, 'gpaCourses': [{'id': 'g1', 'courseId': '7101', 'name': 'Biology', 'letter': 'A', 'percent': None, 'credits': 1, 'level': 'ap', 'include': True}],
            'sims': {'7101': [{'id': 's1', 'name': 'What if', 'changes': {}, 'added': [], 'removed': []}]}}
    s0 = every(sw)['nx:settings']; s0.update({'onboarded': True, 'agreement': {'v': 1, 'at': 1}, 'mode': 'redesigned', 'themeId': 'hanami', 'overrides': {'accent': '#0e7490'}, 'palettes': [{'id': 'p1', 'name': 'Mine', 'colors': {'accent': '#aa3355'}}], 'voice': 'plain'}); s0['features'] = {**s0['features'], 'gradeHistory': True}; s0['sync'] = {**s0.get('sync', {}), 'auto': False}
    put(sw, {'nx:settings': s0, 'nx:data:' + SCOPE: data, 'nx:scope': SCOPE, 'nx:idHosts': {SCOPE.split('|')[0]: True}, 'origin': BASE, 'nx:img:' + SCOPE + ':abcdef0123456789abcdef01': GIF, 'nx:bg': PNG})
    def app(ext, tab=None):
        t = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html%s' % (ext, '#settings?' + '%7B%22tab%22%3A%22data%22%7D' if tab else '')})['targetId']; p = c.attach(t); c.send('Page.enable', session=p); time.sleep(2); return p
    cal = lambda p, op, a: c.ev(p, "chrome.runtime.sendMessage({type:'nxCal',op:'%s',args:%s}).then((r)=>!!r.ok)" % (op, json.dumps(a)))
    p = app(beta, True); check('the beta holds an event of the student\'s own', cal(p, 'saveEvent', {'event': {'title': 'Dentist', 'start': '2027-02-02T09:30', 'end': '2027-02-02T10:15', 'allDay': False}}))
    c.ev(p, "[...document.querySelectorAll('.nx details')].forEach((d)=>{d.open=true});window.__got=null;window.confirm=()=>true;const was=URL.createObjectURL;URL.createObjectURL=(b)=>{b.text().then((t)=>{window.__got=t});return was(b)};1")
    press = lambda p, t: c.ev(p, "(()=>{const b=[...document.querySelectorAll('button')].find((x)=>x.textContent.trim()===%s);if(!b)return false;b.click();return true})()" % json.dumps(t)); text = lambda p: (c.ev(p, "[...document.querySelectorAll('.nx details')].forEach((d)=>{d.open=true})"), c.ev(p, 'document.body.innerText'))[1]
    # Without a password the first press asks: in Nexus's own question, which has an OK of its own.
    press(p, 'Export complete backup'); time.sleep(.6); c.ev(p, "document.querySelector('.question .btn.primary')?.click()"); check('the beta saves a complete backup', until(lambda: c.ev(p, '!!window.__got')))
    saved = c.ev(p, 'window.__got'); path = os.path.join(work, 'backup.json'); open(path, 'w').write(saved); old = every(sw)

    # ---- the store's copy beside it
    store = c.send('Extensions.loadUnpacked', {'path': folder['store']})['id']; ssw = c.worker(store); time.sleep(1.5)
    check('it has another ID, starts empty and has not touched the beta\'s data', [store != beta, [k for k in every(ssw) if k.startswith('nx:data:')], every(sw)['nx:data:' + SCOPE] == old['nx:data:' + SCOPE]], [True, [], True])
    q = app(store); first = text(q); c.shot(q, OUT + '/store-first.png'); check('its welcome says what is read, and speaks of no app that cannot be had', ['Your courses, assignments' in first, 'Nexus Desk' in first], [True, False])
    check('it takes the agreement', press(q, 'Agree and continue')); time.sleep(1); press(q, 'Skip'); time.sleep(1); q = app(store, True); words = text(q)
    check('Settings has the restore, and no Nexus Desk', ['Restore backup' in words, 'Desk' in words], [True, False]); c.shot(q, OUT + '/store-data.png')
    root = c.send('DOM.getDocument', {'depth': -1}, q)['root']['nodeId']; node = c.send('DOM.querySelector', {'nodeId': root, 'selector': 'input[aria-label="Restore from a backup file"]'}, q)['nodeId']; c.send('DOM.setFileInputFiles', {'files': [path], 'nodeId': node}, q)
    check('the file says what is in it before anything changes', until(lambda: '300 grade history readings' in text(q))); press(q, 'Restore this backup'); check('and it is restored and checked', until(lambda: 'Restored and checked' in text(q))); c.shot(q, OUT + '/store-restored.png')
    new = every(ssw); a, b = old['nx:data:' + SCOPE], new['nx:data:' + SCOPE]
    check('all 300 grade readings are the same, value for value', b['gradeHistory'] == a['gradeHistory'] and len(b['gradeHistory']) == 300)
    keys = [k for k in a if a[k] not in ({}, [], '', None)]; check('so is everything else the student made (%d kinds)' % len(keys), [k for k in keys if k != 'shared' and not holds(a[k], b.get(k))], [])
    ev = lambda v: sorted((e['title'], e['start'], e['end']) for k, x in v.items() if k.startswith('nx:cal') for e in x.get('events', {}).values()); check('their events', [ev(new), len(ev(old))], [ev(old), 1])
    check('their pictures', {k: v for k, v in new.items() if k.startswith('nx:img:') or k == 'nx:bg'}, {k: v for k, v in old.items() if k.startswith('nx:img:') or k == 'nx:bg'})
    o, n = old['nx:settings'], new['nx:settings']; mine = {'agreement', 'seenVersion', 'onboardingStep', 'modeChangedAt', 'looks', 'share', 'deskShare', 'onboarded'}
    check('their look and preferences', [k for k in o if k not in mine and o[k] != n.get(k)], [])
    check('the backup signed nobody in: until Schoology is opened, it is nobody\'s', new.get('nx:scope'), None)

    # ---- both switched on
    def page(path='/home'):
        t = c.send('Target.createTarget', {'url': BASE + path})['targetId']; s = c.attach(t); c.send('Page.enable', session=s); return s
    both = page(); time.sleep(5); own = c.ev(both, "[document.documentElement.getAttribute('data-nexus-copy'),document.querySelectorAll('[id=nexus-ext-workspace]').length]", raw=True)
    check('with both on, one of them dresses the page and the other stays away', [own[0] in (beta, store), own[1]], [True, 1]); c.shot(both, OUT + '/both.png')

    # ---- the beta removed, last
    c.send('Extensions.uninstall', {'id': beta}); time.sleep(1); after = every(ssw); check('removing the beta takes nothing from the store\'s copy', [after['nx:data:' + SCOPE]['gradeHistory'] == HISTORY, after['nx:data:' + SCOPE]['notes']], [True, data['notes']])
    n['sync']['auto'] = True; put(ssw, {'nx:settings': n})
    s = page(); check('Schoology is dressed by the store\'s copy, for the same student', [until(lambda: every(ssw).get('nx:scope') == SCOPE), until(lambda: 'Bio' in (c.ev(s, "document.getElementById('nexus-ext-workspace').shadowRoot.querySelector('.wrap,main')?.innerText") or ''), 30)], [True, True]); c.shot(s, OUT + '/store-home.png')
    left = every(ssw)['nx:data:' + SCOPE]; check('with every reading, note and mark still there', [left['gradeHistory'][:300] == HISTORY, left['notes'] == data['notes'], left['completed'] == data['completed']], [True, True, True])
finally: c.close(); srv.stop()
print('RESULT: %d checks, %d failures' % (len(results), results.count(False))); sys.exit(1 if False in results else 0)
