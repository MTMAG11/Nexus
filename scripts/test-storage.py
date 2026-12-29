#!/usr/bin/env python3
"""What a test leaves behind: nothing, however it ends. Run by scripts/check-repo.sh."""
import glob, os, signal, subprocess, sys, time
E2E = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'NexusExtension/tests/e2e'); bad = 0
def mine(pid): return glob.glob('/tmp/nx%d-*' % pid)
def check(name, ok):
    global bad
    print(('ok   ' if ok else 'FAIL ') + name); bad += not ok
# A shell starts what runs in the background (&) deaf to Ctrl-C, and that is inherited: the test of a cancelled script needs it heard (2026-12-29).
signal.signal(signal.SIGINT, signal.default_int_handler)
def script(end): return subprocess.Popen([sys.executable, '-I', '-B', '-c', 'import sys,time,os;sys.path.insert(0,%r);import cdp,tempfile;open(tempfile.mkdtemp()+"/x","w").write("x");print("up",flush=True);%s' % (E2E, end)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
for name, end, sig in (('after success', 'pass', None), ('after a failure', '1/0', None), ('when cancelled', 'time.sleep(30)', signal.SIGINT), ('when terminated', 'time.sleep(30)', signal.SIGTERM)):
    p = script(end); p.stdout.readline(); had = bool(mine(p.pid)) or sig is None
    if sig: p.send_signal(sig)
    p.wait(20); check('nothing stays ' + name, had and not mine(p.pid))
p = script('time.sleep(30)'); p.stdout.readline(); p.kill(); p.wait(); left = mine(p.pid); q = script('pass'); q.wait(20)
check('what a killed script left goes with the next one', left and not mine(p.pid))
sys.exit(1 if bad else 0)
