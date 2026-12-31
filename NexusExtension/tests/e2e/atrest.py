#!/usr/bin/env python3
"""What the store's copy leaves on the disk: nothing that can be read, and nothing lost, also when a record is damaged, the key is gone or Chrome is killed. A real Chrome on one profile, with invented data.
Usage: tests/e2e/atrest.py <store-package folder> [pictures folder]"""
import json, os, sys, tempfile, time
sys.dont_write_bytecode = True; HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from cdp import CDP
EXT = os.path.abspath(sys.argv[1]); OUT = sys.argv[2] if len(sys.argv) > 2 else ''; results = []; SCOPE = 'test.schoology.com|12345'; NOTE = 'zebra-goggles-4417'; COURSE = 'Quokka-Biology-88'
def check(name, got, want=True): ok = got == want; results.append(ok); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %s, want %s' % (str(got)[:500], str(want)[:300])), flush=True)
prof = tempfile.mkdtemp(); PNG = 'data:image/png;base64,' + 'iVBORw0KGgo' + 'A' * 400000
DATA = {'nx:data:' + SCOPE: {'v': 1, 'notes': {'a:9001': {'text': NOTE, 'at': 5}}, 'gradeHistory': [{'c': '101', 'p': '', 'pct': 80 + i / 100, 'at': 1759000000000 + i, 'src': 'schoology'} for i in range(400)]},
        'courses': [{'id': '101', 'name': COURSE, 'listed': True}], 'nx:scope': SCOPE, 'nx:img:' + SCOPE + ':' + 'ab' * 12: PNG, 'zero': 0, 'no': False, 'words': 'grüße 📚', 'list': []}
def start():
    c = CDP(prof); c.known = True; ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']; return c, ext, c.worker(ext)
def on_disk(*words):      # every file of the profile, as bytes
    return sorted({w for d, _, fs in os.walk(prof) for f in fs for b in [open(os.path.join(d, f), 'rb').read() if os.path.isfile(os.path.join(d, f)) else b''] for w in words if w.encode() in b or w.encode('utf-16-le') in b})
def run(work):
    c, ext, sw = start()
    try: return work(c, ext, lambda js: json.loads(c.ev(sw, '(async()=>JSON.stringify(await (%s)))()' % js) or 'null'))
    finally: c.close()
every = 'chrome.storage.local.get(null)'; keys = json.dumps(list(DATA))
def first(c, ext, ev):
    ev('chrome.storage.local.set(%s).then(()=>1)' % json.dumps(DATA)); check('what is kept is read back as it was', ev('chrome.storage.local.get(%s)' % keys), DATA)
    check('a missing value takes the given default', ev("chrome.storage.local.get({nope:7,words:'x'})"), {'nope': 7, 'words': DATA['words']}); check('and one name gives that one', ev("chrome.storage.local.get('zero')"), {'zero': 0})
    # A page of the extension's that does not load the sealing sees what Chrome really holds.
    raw = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/offscreen.html' % ext})['targetId']); time.sleep(.8); held = json.loads(c.ev(raw, 'chrome.storage.local.get(null).then((r)=>JSON.stringify(r))'))
    check('Chrome itself holds only sealed values', [len(held) >= len(DATA), [k for k, v in held.items() if list(v) != ['nxs']] if all(isinstance(v, dict) for v in held.values()) else 'a plain value'], [True, []])
    n = ev("(async()=>{let n=0;const f=()=>{n++};chrome.storage.onChanged.addListener(f);await chrome.storage.local.set({words:'grüße 📚'});await new Promise((r)=>setTimeout(r,150));const same=n;await chrome.storage.local.set({words:'new'});await new Promise((r)=>setTimeout(r,150));chrome.storage.onChanged.removeListener(f);return [same,n]})()"); check('a value written again as it was is no change; another one is one', n, [0, 1])
    ev("chrome.storage.local.set({words:'grüße 📚'}).then(()=>1)"); check('many writes at once keep their order', ev("(async()=>{const w=[];for(let i=0;i<60;i++)w.push(chrome.storage.local.set({n:i}));const r=chrome.storage.local.get('n');await Promise.all(w);return (await r).n})()"), 59)
    p = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % ext})['targetId']); time.sleep(1); check('a page and the worker read each other\'s', c.ev(p, "chrome.storage.local.get('words').then((r)=>r.words)"), DATA['words'])
    t = ev("(async()=>{const a=performance.now();for(let i=0;i<20;i++)await chrome.storage.local.get(null);return (performance.now()-a)/20})()"); check('reading all of it takes little time (%.1f ms)' % t, t < 60); time.sleep(1)
run(first)
check('nothing the student wrote or was called can be found in the browser\'s files', on_disk(NOTE, COURSE, '"gradeHistory"'), [])
def second(c, ext, ev): check('after a restart it is all there, value for value', ev('chrome.storage.local.get(%s)' % keys), DATA); ev("chrome.runtime.getURL('')&&chrome.storage.local.clear().then(()=>chrome.storage.local.set({after:1})).then(()=>1)")
run(second); run(lambda c, ext, ev: check('erased, it is gone, and what came later is kept', [ev("chrome.storage.local.get('courses')"), ev("chrome.storage.local.get('after')")], [{}, {'after': 1}]))
# ---- damage: a record that cannot be opened, a key that is gone, a browser killed in the middle of writing
RAW = 'src/offscreen.html'
def raw_page(c, ext): s = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/%s' % (ext, RAW)})['targetId']); time.sleep(.6); return lambda js: json.loads(c.ev(s, '(async()=>JSON.stringify(await (%s)))()' % js) or 'null')
def until(f, limit=12):
    end = time.time() + limit
    while time.time() < end:
        if f(): return True
        time.sleep(.1)
    return False
D = 'nx:data:' + SCOPE; tried = lambda js: '(async()=>{try{await (%s);return "done"}catch(e){return e.atrest||String(e)}})()' % js
def app(c, ext):
    if ext and c.known: c.vouched(ext)      # the school has named the student
    s = c.attach(c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/app/app.html' % ext})['targetId']); return s, lambda: c.ev(s, "document.body?document.body.innerText:''") or ''
press = lambda c, s, t: c.ev(s, "(()=>{const b=[...document.querySelectorAll('button')].filter((x)=>x.textContent.trim()===%s).pop();if(!b)return false;b.click();return true})()" % json.dumps(t))
SETTINGS = {'nx:settings': {'onboarded': True, 'agreement': {'v': 1, 'at': 1}, 'themeId': 'midnight'}}
def damaged(c, ext, ev):
    ev('chrome.storage.local.set(%s).then(()=>1)' % json.dumps({**DATA, **SETTINGS})); raw = raw_page(c, ext)
    sealed = raw('chrome.storage.local.get(%s)' % json.dumps(D))[D]['nxs']; mid = len(sealed) // 2; bad = {'cipher': sealed[:mid] + ('A' if sealed[mid] != 'A' else 'B') + sealed[mid + 1:], 'cut': sealed[:40], 'letters': '***not base64***', 'empty': '', 'shape': 7}
    for name, v in bad.items():
        raw('chrome.storage.local.set(%s).then(()=>1)' % json.dumps({D: {'nxs': v}})); got = [ev(tried('chrome.storage.local.get(%s)' % json.dumps(D))), ev(tried('chrome.storage.local.get(null)')), ev(tried('chrome.storage.local.set(%s)' % json.dumps({D: {'v': 1}})))]
        check('damaged (%s): reading fails, writing over it is refused, the record stays' % name, [got, raw('chrome.storage.local.get(%s)' % json.dumps(D))], [['damaged'] * 3, {D: {'nxs': v}}])
    raw('chrome.storage.local.set(%s).then(()=>1)' % json.dumps({D: {'nxs': bad['cipher']}})); check('the others can still be read and written', [ev("chrome.storage.local.get('courses')"), ev("chrome.storage.local.set({zero:5}).then(()=>chrome.storage.local.get('zero'))")], [{'courses': DATA['courses']}, {'zero': 5}])
    check('a sealed value put under another name is not taken', [raw("chrome.storage.local.get('words').then((r)=>chrome.storage.local.set({moved:r.words})).then(()=>1)"), ev(tried("chrome.storage.local.get('moved')")), raw("chrome.storage.local.remove('moved').then(()=>1)")], [1, 'damaged', 1])
    worker = c.ev(c.worker(ext), "(async()=>{const a=await handlers.nxOp({name:'setNote',args:{key:'a:1',text:'x'}},{url:OWN}).then(()=>'saved',()=>'refused');return a})()"); check('the worker saves no note over it', worker, 'refused')
    s, words = app(c, ext); check('the student is told, and nothing looks empty', [until(lambda: 'couldn’t open some of your saved stuff' in words()), 'notes, marks, tasks and grade history' in words(), 'damaged' in words(), NOTE in words()], [True, True, True, False])
    press(c, s, 'Try again'); time.sleep(.8); check('trying again changes nothing', [raw('chrome.storage.local.get(%s)' % json.dumps(D)), 'couldn’t open some of your saved stuff' in words()], [{D: {'nxs': bad['cipher']}}, True])
    if OUT: c.shot(s, os.path.join(OUT, 'atrest-damaged.png'))
    press(c, s, 'Set it aside and go on'); time.sleep(.3); press(c, s, 'Cancel'); time.sleep(.3); check('a question first; no is no', D in raw('chrome.storage.local.get(null)')); press(c, s, 'Set it aside and go on'); time.sleep(.3); press(c, s, 'OK')
    check('set aside, Nexus goes on', until(lambda: 'couldn’t open some of your saved stuff' not in words() and len(words()) > 20)); held = raw('chrome.storage.local.get(null)'); aside = [v for k, v in held.items() if k.startswith('nx:aside:')]
    check('what was damaged is kept as it was, once', [[a['name'], a['value']] for a in aside], [[D, {'nxs': bad['cipher']}]]); check('nothing else was touched, and the copy is not part of what Nexus reads', [ev("chrome.storage.local.get(['courses','nx:scope'])"), [k for k in ev('chrome.storage.local.get(null).then(Object.keys)') if 'aside' in k], ev('NexusAtRest.look()')], [{'courses': DATA['courses'], 'nx:scope': SCOPE}, [], {'ok': True, 'why': '', 'names': []}])
    ev('chrome.storage.local.set(%s).then(()=>1)' % json.dumps({D: DATA[D]})); check('a record put back afterwards is an ordinary one', ev('chrome.storage.local.get(%s)' % json.dumps(D)), {D: DATA[D]})
run(damaged)
def killed(c, ext, ev):      # ended in the middle of many writes, as when the power goes
    ev("(()=>{let i=0;const go=()=>chrome.storage.local.set({turn:i,twin:i,filler:'x'.repeat(20000)+i++}).then(go);go();return 1})()"); time.sleep(1.2); c.p.kill(); c.p.wait()
c, ext, sw = start(); killed(c, ext, lambda js: json.loads(c.ev(sw, '(async()=>JSON.stringify(await (%s)))()' % js) or 'null')); c.close()
run(lambda c, ext, ev: check('killed while writing: everything opens, and what was written together is together', [ev('NexusAtRest.look()')['ok'], ev("chrome.storage.local.get(['turn','twin','filler']).then((r)=>r.turn>0&&r.turn===r.twin&&r.filler==='x'.repeat(20000)+r.turn)"), ev('chrome.storage.local.get(%s)' % json.dumps(D))[D] == DATA[D]], [True, True, True]))
def lose(c, ext, ev): raw = raw_page(c, ext); raw("new Promise((ok)=>{const r=indexedDB.open('nexus-atrest',1);r.onsuccess=()=>{const t=r.result.transaction('key','readwrite');t.objectStore('key').clear();t.oncomplete=()=>{r.result.close();ok(1)}}})"); return raw('chrome.storage.local.get(null)')
was = run(lose); names = sorted(k for k in was if not k.startswith('nx:aside:'))
def missing(c, ext, ev):
    c.known = False; raw = raw_page(c, ext); check('without the key: nothing is taken for empty, and no other key is made', [ev(tried('chrome.storage.local.get(null)')), ev(tried("chrome.storage.local.get({'nx:settings':1})")), ev(tried("chrome.storage.local.set({'nx:settings':{}})")), ev(tried("chrome.storage.local.set({brandnew:1})"))], ['key'] * 4)
    check('every record is as it was', raw('chrome.storage.local.get(null)') == was); s, words = app(c, ext); check('the student is told', until(lambda: 'The key to it is missing' in words())); time.sleep(.5); check('and looking changed nothing', raw('chrome.storage.local.get(null)') == was)
    if OUT: c.shot(s, os.path.join(OUT, 'atrest-key.png'))
    press(c, s, 'Set it aside and go on'); time.sleep(.3); press(c, s, 'OK'); check('set aside, Nexus begins anew', until(lambda: 'couldn’t open some of your saved stuff' not in words() and len(words()) > 20)); held = raw('chrome.storage.local.get(null)'); aside = {v['name']: v['value'] for k, v in held.items() if k.startswith('nx:aside:') and v['name'] in names and v['value'] == was.get(v['name'])}
    check('all of it is kept, unchanged', aside == {k: was[k] for k in names}); check('and what is written now is sealed and read', [ev("chrome.storage.local.set({fresh:'yes'}).then(()=>chrome.storage.local.get('fresh'))"), list(raw("chrome.storage.local.get('fresh')")['fresh'])], [{'fresh': 'yes'}, ['nxs']])
run(missing)
def restored(c, ext, ev):      # a backup of before, into the browser that lost its key
    good = {'nx:data:' + SCOPE: DATA[D], 'nx:scope': SCOPE, 'nx:idHosts': {'test.schoology.com': True}, **SETTINGS}; r = ev("(async()=>{const b=JSON.stringify(NexusBackup.build(%s,{scope:%s,everyAccount:false,product:'x',manifest:'1',now:Date.now()}));return handlers.nxRestore({text:b,prefer:'file'})})()" % (json.dumps(good), json.dumps(SCOPE)))
    d = ev('chrome.storage.local.get(%s)' % json.dumps(D)).get(D) or {}; check('a backup gives it all back: the note and every grade reading', [r['ok'], d.get('notes', {}).get('a:9001', {}).get('text'), len(d.get('gradeHistory', [])), [g['pct'] for g in d.get('gradeHistory', [])] == [g['pct'] for g in DATA[D]['gradeHistory']]], [True, NOTE, 400, True])
    check('erasing everything takes the copies too', [ev('handlers.nxEraseAll().then((r)=>r.ok)'), [k for k in raw_page(c, ext)('chrome.storage.local.get(null)') if 'aside' in k]], [True, []])
run(restored)
print('RESULT: %d checks, %d failures' % (len(results), results.count(False))); sys.exit(1 if False in results else 0)
