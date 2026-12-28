#!/usr/bin/env python3
"""Measures how long a FIRST RUN takes in a real Chrome with the packaged extension, against the synthetic site.
Usage: perf.py <extracted-package-folder> <scenario> <latency-seconds> [--click]   (--click: press Refresh like a V1.0.x user would)
Prints one JSON line. Local synthetic measurements only; not real Schoology."""
import sys, os, time, json, tempfile
sys.dont_write_bytecode = True   # Chrome will not load a folder holding __pycache__
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'e2e'))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cdp import CDP
import synth

SCEN = {'small': dict(courses=3, top=2, depth=2, per_folder=4), 'typical': dict(courses=7, top=3, depth=3, per_folder=3), 'large': dict(courses=8, top=4, depth=3, per_folder=5)}
EXT, scen, latency = sys.argv[1], sys.argv[2], float(sys.argv[3]); click = '--click' in sys.argv
opts = dict(a.split('=') for a in sys.argv[4:] if '=' in a)
CAP = float(opts.get('cap', 300))
model = synth.build(**SCEN[scen])
stall = [s for s in opts.get('stall', '').split(',') if s]; fail = [s for s in opts.get('fail', '').split(',') if s]
PORT = int(opts.get('port', 8443))
srv = synth.Site(model, latency=latency, stall=stall, fail=fail, login=opts.get('login') == '1', port=PORT)
BASE = 'https://test.schoology.com:%d' % PORT
c = CDP(tempfile.mkdtemp())
out = {'scenario': scen, 'latency_s': latency, 'courses': len(model['courses']), 'assignments': len(model['assignments']), 'folders': len(model['folders'])}
try:
    ext = c.send('Extensions.loadUnpacked', {'path': EXT})['id']; time.sleep(1.5)
    sw = next(t for t in c.send('Target.getTargets')['targetInfos'] if t['type'] == 'service_worker' and ext in t['url'])
    s_sw = c.attach(sw['targetId'])
    # The student has agreed (1.4.14 reads nothing before that); older packages ignore the extra value.
    c.ev(s_sw, "chrome.storage.local.get('nx:settings').then(r=>chrome.storage.local.set({'nx:settings':{...(r['nx:settings']||{}),onboarded:true,agreement:{v:1,at:Date.now()}}})).then(()=>1)")
    srv.reset()
    t0 = time.time()
    tid = c.send('Target.createTarget', {'url': BASE + '/home'})['targetId']; s = c.attach(tid); c.send('Page.enable', session=s)
    # the interface: time until the Nexus launcher (or workspace) exists on the page
    ui_at = None; first_course = None; all_courses = None; first_items = None; upcoming = None; done_at = None; peak = {}
    want = len(model['courses']); near = sum(len(v) for v in model['calendar'].values())
    clicked = False
    snap_js = """chrome.storage.local.get(['courses','items','sync','lastSync','nx:index']).then(r=>{const it=Object.values(r.items||{});const now=Date.now();
      return JSON.stringify({courses:(r.courses||[]).length,items:it.length,soon:it.filter(i=>i.due&&Date.parse(i.due.length==10?i.due+'T12:00':i.due)>now-864e5&&Date.parse(i.due.length==10?i.due+'T12:00':i.due)<now+7*864e5).length,
      running:!!(r.sync&&r.sync.running),mode:r.sync&&r.sync.mode,last:r.lastSync&&r.lastSync.status,idx:r['nx:index']&&{done:r['nx:index'].done,left:(r['nx:index'].queue||[]).length,status:r['nx:index'].status}})})"""
    last = None; index_done = None; at_scan = None; last_try = 0; ps = None
    while time.time() - t0 < CAP:
        if ui_at is None and c.ev(s, "!!document.querySelector('[id^=nexus-ext]')"): ui_at = time.time() - t0
        if click and not clicked and ui_at is not None and time.time() - last_try > 2:
            # Like a V1.0.x user pressing Refresh: tried again until the extension knows the school (the page tells it a moment after loading).
            last_try = time.time()
            if ps is None:
                ptid = c.send('Target.createTarget', {'url': 'chrome-extension://%s/src/popup.html' % ext})['targetId']; ps = c.attach(ptid); time.sleep(0.8)
            r = json.loads(c.ev(ps, "chrome.runtime.sendMessage({type:'startSync', mode:'quick'}).then(r=>JSON.stringify(r))") or '{}')
            if r.get('ok'): clicked = True; out['click_s'] = time.time() - t0
        snap = json.loads(c.ev(s_sw, snap_js)); t = time.time() - t0; last = snap
        if first_course is None and snap['courses'] > 0: first_course = t
        if all_courses is None and snap['courses'] >= want: all_courses = t
        if first_items is None and snap['items'] > 0: first_items = t
        if upcoming is None and snap['soon'] >= max(1, near): upcoming = t
        started = clicked or snap['running'] or snap['courses'] > 0
        if started and not snap['running'] and (snap.get('last') or snap['courses']) and (all_courses is not None):
            if done_at is None: done_at = t; at_scan = len(srv.requests())
            if opts.get('index') != '1' or not (snap.get('idx') and snap['idx'].get('status') in ('running', 'pending')):
                index_done = t if snap.get('idx') and snap['idx'].get('status') == 'done' else None; break
        time.sleep(0.25)
    reqs = srv.requests()
    mem = json.loads(c.ev(s_sw, "chrome.storage.local.getBytesInUse(null).then(b=>JSON.stringify(b))"))
    paths = [p[1] for p in reqs]
    from collections import Counter
    dup = sum(v - 1 for v in Counter(paths).values() if v > 1)
    out.update({'ui_ready_s': ui_at, 'first_course_card_s': first_course, 'all_course_cards_s': all_courses, 'first_assignment_s': first_items, 'upcoming_s': upcoming, 'scan_finished_s': done_at,
                'requests': len(reqs), 'duplicate_requests': dup, 'by_kind': {k: sum(1 for p in paths if p.startswith(k)) for k in ('/courses', '/course/', '/assignment/')},
                'requests_at_scan_finish': at_scan, 'index_finished_s': index_done, 'storage_bytes': mem, 'final': last, 'capped': done_at is None})
    print(json.dumps(out))
finally:
    c.close(); srv.stop()
