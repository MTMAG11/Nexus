#!/usr/bin/env python3
"""What scripts/swift-tests.py makes of runs that went well, failed, and stopped in the middle. Part of check-repo.sh."""
import importlib.util, os, sys
sys.dont_write_bytecode = True
s = importlib.util.spec_from_file_location('t', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'swift-tests.py')); t = importlib.util.module_from_spec(s); s.loader.exec_module(t)
line = lambda n, w: "Test Case '-[A.B %s]' %s%s" % (n, w, '.' if w == 'started' else ' (0.001 seconds).')
run = lambda *p: '\n'.join(line(n, w) for n, ws in p for w in ws.split())
listed = ['A.B/one', 'A.B/two', 'A.B/three']; good = run(('one', 'started passed'), ('two', 'started passed'), ('three', 'started passed'))
def expect(what, got, code, *words):
    text = '\n'.join(got[1])
    if got[0] != code or any(w not in text for w in words): sys.exit('FAIL: %s\n%s\n%s' % (what, got[0], text))
expect('a complete run', t.judge(listed, good, 0), 0, '3 of 3')
expect('a failure', t.judge(listed, good.replace("two]' passed", "two]' failed"), 1), 1, 'FAILED: A.B/two')
cut = run(('one', 'started passed'), ('two', 'started'))
for code in (0, 1, -9): expect('an early end, exit %s' % code, t.judge(listed, cut, code), 1, 'NEVER ENDED: A.B/two', 'NEVER BEGAN: 1')
expect('a bundle that never ran', t.judge(listed, run(('one', 'started passed')), 0), 1, 'NEVER BEGAN: 2')
expect('nothing ran, and the tool was content', t.judge(listed, 'Executed 0 tests, with 0 failures', 0), 1, 'NEVER BEGAN: 3')
expect('no tests at all', t.judge([], '', 0), 1, 'NO TESTS FOUND')
expect('all passed, and the process ended badly', t.judge(listed, good, 139), 1, 'ENDED WITH 139')
expect('a skipped test', t.judge(listed, good.replace("two]' passed", "two]' skipped"), 0), 2, '1 skipped')
print('swift-tests: passed')
