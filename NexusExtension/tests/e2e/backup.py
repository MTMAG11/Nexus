#!/usr/bin/env python3
"""The backup screen as a student uses it: choose a file, read what is in it, restore it. Temporary profile, invented data.
Usage: tests/e2e/backup.py <extracted-extension-folder> <screenshot-folder>
"""
import sys, os, time, json, tempfile
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP

EXT, OUT = sys.argv[1], sys.argv[2]
results = []
def check(name, ok, detail=''):
    results.append(bool(ok)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> ' + str(detail)), flush=True)

scope = 'test.schoology.com|12345'
data = {'v': 1, 'notes': {'a:9001': {'text': 'bring goggles', 'at': 5}}, 'completed': {'9001': 1},
        'gradeHistory': [{'c': '101', 'p': '', 'l': 'A', 'pct': 93.1, 'at': 1761000000000, 'src': 'schoology'}]}
backup = {'format': 'nexus-extension-backup', 'formatVersion': 1, 'schema': 2, 'product': '1.3.5', 'createdAt': '2026-12-16T12:00:00Z',
          'settings': {'themeId': 'rose'}, 'background': None, 'idHosts': {'test.schoology.com': True},
          'accounts': [{'scope': scope, 'data': data, 'images': {}, 'excludedCourses': []}]}
work = tempfile.mkdtemp()
good, bad = os.path.join(work, 'backup.json'), os.path.join(work, 'broken.json')
open(good, 'w').write(json.dumps(backup)); open(bad, 'w').write(json.dumps(backup)[:80])

c = CDP(tempfile.mkdtemp())
try:
    ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']; time.sleep(2)
    def open_page():
        t = c.send('Target.createTarget', {'url': 'chrome-extension://' + ext + '/src/app/app.html#settings?%7B%22tab%22%3A%22data%22%7D'})['targetId']
        p = c.attach(t); c.send('Page.enable', session=p); time.sleep(3); return p
    p = open_page()
    c.ev(p, "chrome.storage.local.get('nx:settings').then(r=>chrome.storage.local.set({'nx:settings':{...r['nx:settings'],onboarded:true,agreement:{v:1,at:1}}})).then(()=>1)")
    c.send('Page.reload', session=p); time.sleep(3)
    text = lambda: c.ev(p, 'document.body.innerText')
    check('the data tab offers a complete backup, restore and preferences only', all(x in text() for x in ('Export complete backup', 'Restore backup', 'Export preferences only')), text()[:500])
    def choose(path):
        root = c.send('DOM.getDocument', {'depth': -1}, p)['root']['nodeId']
        node = c.send('DOM.querySelector', {'nodeId': root, 'selector': 'input[aria-label="Restore from a backup file"]'}, p)['nodeId']
        c.send('DOM.setFileInputFiles', {'files': [path], 'nodeId': node}, p); time.sleep(2)
    stored = lambda: json.loads(c.ev(p, "chrome.storage.local.get(null).then(r=>JSON.stringify(r))"))
    choose(bad)
    check('a damaged file is refused and nothing is stored', 'cannot be read' in text() and 'nx:data:' + scope not in stored(), text()[-300:])
    choose(good)
    shown = text()
    check('what is in the file is shown before anything changes', 'test.schoology.com' in shown and '1 grade history readings' in shown and '12345' not in shown and 'nx:data:' + scope not in stored(), shown[-600:])
    c.shot(p, OUT + '/backup-summary.png')
    c.ev(p, "[...document.querySelectorAll('button')].find(b=>b.textContent==='Restore this backup').click()"); time.sleep(3)
    now = stored()
    got = now.get('nx:data:' + scope, {})
    check('Restore stores it and says so', 'Restored and checked' in text() and got.get('gradeHistory') == data['gradeHistory'] and got.get('notes') == data['notes'] and now['nx:settings']['themeId'] == 'rose', (text()[-300:], got.get('gradeHistory')))
    check('restoring signed nobody in', not now.get('nx:scope'))
    c.shot(p, OUT + '/backup-done.png')
finally:
    c.close()
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if False in results else 0)
