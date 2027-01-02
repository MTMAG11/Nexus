#!/usr/bin/env python3
"""On Windows, Android and Linux the list of tests is written by SwiftPM, and it cannot hold a class of @CoreActor in which some tests are async and some are not: nothing of
Shared/Tests compiles there then, while it does on a Mac. So in such a class all of them are async."""
import glob, os, re, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')); bad = []
for f in sorted(glob.glob('Shared/Tests/*/*.swift')):
    for m in re.finditer(r'@CoreActor (?:final )?class (\w+): XCTestCase \{(.*?)(?=\n(?:@CoreActor )?(?:final )?class \w+: XCTestCase|\Z)', open(f, encoding='utf-8').read(), re.S):
        tests = re.findall(r'((?:@\w+ |nonisolated )*)func (test\w+)\(\)( async)?', m[2])
        if any(a for _, _, a in tests): bad += [f'{f}: {m[1]}.{n} has to be async' for p, n, a in tests if not a and 'nonisolated' not in p]
print('\n'.join(bad) or 'Tests can be listed on every system.'); sys.exit(bool(bad))
