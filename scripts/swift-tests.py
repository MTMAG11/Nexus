#!/usr/bin/env python3
"""Runs the Swift tests of one package and believes only a complete run.
Usage: scripts/swift-tests.py <package-folder> [--no-build]        (TZ is passed on: the shared core is run as if elsewhere)

`swift test` ends with one number, and a filter over its output can make an early end look like success. So the tests that exist
(`swift test list`) are compared with those that began and ended. The whole output and the exit code are kept in <package>/.build/test-logs/.
Exit: 0 every test ran and passed, 1 a test failed or the run was not complete, 2 nothing failed but some were skipped.
"""
import atexit, os, re, shutil, signal, socket, subprocess, sys, tempfile, time

# Need a second machine, or the service: another script runs them, and says so when they fail.
ELSEWHERE = {'testAnotherMachineOnAnotherSystem': 'scripts/meet.sh, with an Android device', **dict.fromkeys(('testThroughTheService', 'testWhatALostDeviceCannotDo', 'testTheWholeWay', 'testAnAccountOnTwoDevices', 'testTheFolderInGoogleDrive', 'testWithABrowserInGoogleDrive', 'testTwoComputersThroughGoogleDrive',
             'testFeedbackAndWhatOthersMade', 'testPublishingWithoutAnAccount', 'testAskingAgainIsTheSameQuestion', 'testGoogleCalendarHere', 'testMovingToAnotherGoogleAccount',
             'testGoogleCalendar', 'testSchoolworkInGoogleCalendar', 'testWithABrowserOnTheOtherSide'), 'Cloud/test/apps.mjs and drive.mjs, with the service and a stand-in for Google on this computer')}
CASE = re.compile(r"Test Case '-\[(\S+) (\w+)\]' (started|passed|failed|skipped)")

def judge(listed, output, code):
    """What a run means: (exit code, lines to print). `listed` are the names `swift test list` gives."""
    began, ended = [], {}
    for suite, test, what in CASE.findall(output):
        name = suite + '/' + test
        if what == 'started': began.append(name)
        else: ended[name] = what
    failed = sorted(n for n, w in ended.items() if w == 'failed'); skipped = sorted(n for n, w in ended.items() if w == 'skipped')
    cut = [n for n in began if n not in ended]; never = sorted(set(listed) - set(began))
    out = ['%d of %d tests ended: %d passed, %d failed, %d skipped; exit code %s' % (len(ended), len(listed), len(ended) - len(failed) - len(skipped), len(failed), len(skipped), code)]
    out += ['FAILED: ' + n for n in failed]
    out += ['BEGAN AND NEVER ENDED: %s. The test process ended there.' % n for n in cut]
    if never: out.append('NEVER BEGAN: %d tests, the first is %s' % (len(never), never[0]))
    if not listed: out.append('NO TESTS FOUND: that is not a pass')
    if code != 0 and not failed: out.append('THE RUN ENDED WITH %s, although no test failed' % code)
    if cut: out.append("If macOS has no crash report: /usr/bin/log show --last 5m --predicate 'eventMessage CONTAINS \"Detected process suspension\"'. It can take a new process for an "
                       "old suspended one of the same number and end it (docs/development.md). Run again, and keep this log.")
    bad = failed or cut or never or not listed or code != 0
    return (1 if bad else 2 if skipped else 0), out

def main():
    pkg = os.path.abspath(sys.argv[1]); logs = os.path.join(pkg, '.build', 'test-logs'); os.makedirs(logs, exist_ok=True)
    if '--no-build' not in sys.argv:
        b = subprocess.run(['swift', 'build', '--build-tests'], cwd=pkg, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if b.returncode: print(b.stdout[-6000:]); print('THE TESTS DO NOT BUILD (%d)' % b.returncode); return 1
    l = subprocess.run(['swift', 'test', 'list', '--skip-build'], cwd=pkg, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    listed = [x.strip() for x in l.stdout.splitlines() if re.fullmatch(r'\w+\.\w+/\w+(\(\))?', x.strip())]
    away = [n for n in listed if n.split('/')[-1].rstrip('()') in ELSEWHERE]; listed = [n for n in listed if n not in away]
    path = os.path.join(logs, '%s-%s.log' % (time.strftime('%Y%m%d-%H%M%S'), os.environ.get('TZ', 'local').replace('/', '-')))
    began = time.time()
    room = tempfile.mkdtemp(prefix='nx%d-' % os.getpid(), dir='/tmp'); atexit.register(shutil.rmtree, room, True)      # what the tests write goes with the run
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    env = dict(os.environ, TMPDIR=room + '/'); server = os.path.join(pkg, 'Tests', 'webdav.py')
    if os.path.exists(server):      # the tests of sharing through a server get one, on this machine only
        with socket.socket() as k: k.bind(('127.0.0.1', 0)); port = k.getsockname()[1]
        web = subprocess.Popen([sys.executable, '-I', '-B', server, str(port), os.path.join(room, 'dav')], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); atexit.register(web.kill); env['NEXUS_DAV'] = 'http://127.0.0.1:%d' % port
        for _ in range(50):
            with socket.socket() as k:
                if k.connect_ex(('127.0.0.1', port)) == 0: break
            time.sleep(0.1)
    with open(path, 'w') as f:
        f.write('listed: %d (exit %d)\n' % (len(listed), l.returncode)); f.flush()
        code = subprocess.run(['swift', 'test', '--skip-build'] + [a for n in away for a in ('--skip', n.split('/')[-1].rstrip('()'))], cwd=pkg, stdout=f, stderr=subprocess.STDOUT, env=env).returncode
        f.write('\nexit code: %d\n' % code)
    text = open(path, errors='replace').read(); rc, lines = judge(listed, text, code)
    if l.returncode: rc = 1; lines.append('THE LIST OF TESTS COULD NOT BE READ (%d)' % l.returncode)
    for e in sorted({x for x in text.splitlines() if ': error:' in x}): print(e)
    print('\n'.join(['%s, %ds' % (os.path.basename(pkg), time.time() - began)] + lines + ['run elsewhere: %s (%s)' % (n, ELSEWHERE[n.split('/')[-1].rstrip('()')]) for n in away] + ['log: ' + path]))
    return rc

if __name__ == '__main__': sys.exit(main())
