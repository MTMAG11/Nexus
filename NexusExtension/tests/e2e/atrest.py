#!/usr/bin/env python3
"""What the store's copy leaves on the disk: nothing that can be read, and nothing lost. A real Chrome, started three times on one profile, with invented data.
Usage: tests/e2e/atrest.py <store-package folder>"""
import json, os, sys, tempfile, time
sys.dont_write_bytecode = True; HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from cdp import CDP
EXT = os.path.abspath(sys.argv[1]); results = []; SCOPE = 'test.schoology.com|12345'; NOTE = 'zebra-goggles-4417'; COURSE = 'Quokka-Biology-88'
def check(name, got, want=True): ok = got == want; results.append(ok); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> got %s, want %s' % (str(got)[:500], str(want)[:300])), flush=True)
prof = tempfile.mkdtemp(); PNG = 'data:image/png;base64,' + 'iVBORw0KGgo' + 'A' * 400000
DATA = {'nx:data:' + SCOPE: {'v': 1, 'notes': {'a:9001': {'text': NOTE, 'at': 5}}, 'gradeHistory': [{'c': '101', 'p': '', 'pct': 80 + i / 100, 'at': 1759000000000 + i, 'src': 'schoology'} for i in range(400)]},
        'courses': [{'id': '101', 'name': COURSE, 'listed': True}], 'nx:scope': SCOPE, 'nx:img:' + SCOPE + ':' + 'ab' * 12: PNG, 'zero': 0, 'no': False, 'words': 'grüße 📚', 'list': []}
def start():
    c = CDP(prof); ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']; return c, ext, c.worker(ext)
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
print('RESULT: %d checks, %d failures' % (len(results), results.count(False))); sys.exit(1 if False in results else 0)
