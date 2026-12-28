#!/usr/bin/env python3
"""Opens one test page in a browser of its own, waits for its result and writes the finished page to a file.

  python3 -I -B tests/page.py sync out.html [seconds]      Exit: 0 the page said RESULT, 1 it did not in time.

Real time, on purpose. Chrome's --virtual-time-budget runs its clock ahead while a page waits for something outside its own
thread (a stream, a lock, a hash), so under load the clock ran out first and the page was read half done: 10 of 24 runs."""
import os, shutil, sys, tempfile, time
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(here, 'e2e'))
import cdp
cdp.CHROME = os.environ.get('CHROME') or cdp.CHROME
page, out, limit = sys.argv[1], sys.argv[2], float(sys.argv[3]) if len(sys.argv) > 3 else 120
os.environ['NEXUS_TEST_DEADLINE'] = str(int(limit) + 60); profile = tempfile.mkdtemp(prefix='nexus-page-'); done = False
try:
    c = cdp.CDP(profile, ['--allow-file-access-from-files', *os.environ.get('CHROME_FLAGS', '').split()])
    s = c.attach(c.send('Target.createTarget', {'url': 'file://' + os.path.join(here, page + '.test.html')})['targetId'])
    end = time.time() + limit
    while time.time() < end and not done:
        try: done = c.ev(s, "/(^|\\n)RESULT: \\d+ checks/.test(document.getElementById('out')?.textContent || '')") is True
        except (RuntimeError, TimeoutError): pass      # between two documents
        if not done: time.sleep(.1)
    open(out, 'w').write('<!DOCTYPE html>' + c.ev(s, 'document.documentElement.outerHTML'))
finally:
    try: c._kill()
    except NameError: pass
    shutil.rmtree(profile, ignore_errors=True)
sys.exit(0 if done else 1)
