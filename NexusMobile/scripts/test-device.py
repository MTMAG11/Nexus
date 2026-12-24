#!/usr/bin/env python3
"""scripts/device.sh with stand-ins for Xcode's tools: no phone, no account. What each command would do to which app on the phone.
The mistake this guards against (found 2026-12-24): starting the copy somebody uses with "-reset"."""
import os, subprocess, tempfile
here = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); bad = 0
def check(n, ok, d=''):
    global bad; bad += not ok; print(('ok   ' if ok else 'FAIL ') + n + ('' if ok else ' -> ' + str(d)[:300]))
with tempfile.TemporaryDirectory() as t:
    log = t + '/log'; open(t + '/local', 'w').write('TEAM=ABCDE12345\nPHONE=invented-phone\n')
    for n in ('xcodebuild', 'xcrun', 'xcodegen'):
        open(f'{t}/{n}', 'w').write(f'#!/bin/bash\necho "{n} $*" >> {log}\n' + ('[ "$FAILS" != 1 ] || exit 65\n' if n == 'xcodebuild' else '') + 'exit 0\n'); os.chmod(f'{t}/{n}', 0o755)
    def run(*a, **e):
        open(log, 'w').close(); r = subprocess.run([here + '/scripts/device.sh', *a], env=dict(os.environ, PATH=t + ':' + os.environ['PATH'], DEVICE_LOCAL=t + '/local', TICK='.2', **e), capture_output=True, text=True, timeout=60); return r.returncode, r.stdout, open(log).read().splitlines()
    dev, test = 'dev.nexus.abcde12345.mobile', 'dev.nexus.abcde12345.test.mobile'
    for a in (['mobile'], [], ['schoology'], ['own'], ['signin'], ['mobile', 'sample']):
        _, _, l = run(*a); name = ' '.join(a) or '(nothing)'
        check(f'{name}: nothing is erased', not any('-reset' in x or '-sample' in x or 'uninstall' in x for x in l), l)
        check(f'{name}: the test copy is not touched', not any('.test' in x for x in l), l)
    _, _, l = run('sample'); go = [x for x in l if 'process launch' in x]; check('sample starts the test copy only', len(go) == 1 and f' {test} -reset -sample busy' in go[0], go)
    check('and builds it apart', all('DD-device-test' in x for x in l if x.startswith('xcodebuild')), l)
    _, _, l = run('test'); check('test runs in the test copy only', any('NEXUS_ID=dev.nexus.abcde12345.test ' in x for x in l) and not any(dev in x for x in l), l)
    _, _, l = run('clean'); gone = [x.split()[-1] for x in l if 'uninstall' in x]; check('clean never removes a copy somebody uses', gone and dev not in gone and 'dev.nexus.abcde12345.schoology' not in gone and all('.test' in g or g.endswith('xctrunner') for g in gone), gone)
    c, o, l = run('own', FAILS='1'); check('a failed run is tidied up, and still counts as failed', c != 0 and any('testPutBack' in x for x in l), (c, l))
    c, o, l = run('nonsense'); check('an unknown word does nothing', c == 2 and not l, l)
raise SystemExit(1 if bad else 0)
