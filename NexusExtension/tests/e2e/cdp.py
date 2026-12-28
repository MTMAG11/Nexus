import json, os, subprocess, sys, time, tempfile, base64, select, shutil, atexit, signal
# Everything a script writes to a temporary place goes into one folder of its own, which is removed however the script ends: done, failed, cut off
# or out of time. After a hard kill the next script (or scripts/storage.sh) removes it. Left alone, such profiles once came to 47 GB.
def _alive(pid):
    try: os.kill(pid, 0); return True
    except ProcessLookupError: return False
    except OSError: return True
def _room():
    for n in os.listdir('/tmp'):
        old = n[2:].split('-')[0] if n.startswith('nx') and '-' in n else ''
        if old.isdigit() and not _alive(int(old)): shutil.rmtree('/tmp/' + n, ignore_errors=True)
    room = tempfile.mkdtemp(prefix='nx%d-' % os.getpid(), dir='/tmp'); tempfile.tempdir = os.environ['TMPDIR'] = room; return room
ROOM = _room()
def leave(owner=os.getpid()):
    if os.getpid() != owner: return      # a copy of this process, started for a moment to become another program
    for _ in range(20):                  # a browser that was just ended may still be writing
        shutil.rmtree(ROOM, ignore_errors=True)
        if not os.path.exists(ROOM): return
        time.sleep(.1)
atexit.register(leave)                   # registered first, so it runs last, after the browsers are gone
for _s in (signal.SIGTERM, signal.SIGHUP): signal.signal(_s, lambda n, _: sys.exit(128 + n))
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
class CDP:
    def __init__(self, profile, extra=()):
        a_r, a_w = os.pipe(); b_r, b_w = os.pipe()   # a: we write -> chrome fd3 ; b: chrome fd4 -> we read
        def pre():
            os.dup2(a_r, 3); os.dup2(b_w, 4)
        args = [CHROME, '--headless=new', '--no-first-run', '--no-default-browser-check', '--disable-gpu', '--user-data-dir=' + profile,
                '--enable-unsafe-extension-debugging', '--remote-debugging-pipe', '--window-size=1400,900',
                '--host-resolver-rules=MAP test.schoology.com 127.0.0.1, MAP images.cdn-nexus-test.com 127.0.0.1', '--ignore-certificate-errors', *extra, 'about:blank']
        self.p = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, preexec_fn=pre, close_fds=True, pass_fds=(3, 4))
        os.close(a_r); os.close(b_w)
        # Whatever happens to the script, the browser it started is killed (never a stray Chrome), and a script that runs longer
        # than NEXUS_TEST_DEADLINE seconds (default 1500) stops itself with a clear message instead of hanging.
        atexit.register(self._kill)
        deadline = int(os.environ.get('NEXUS_TEST_DEADLINE', '1500'))
        if deadline and hasattr(signal, 'SIGALRM'):
            def late(*_): print('TIMEOUT: test run exceeded %d s' % deadline, flush=True); self._kill(); leave(); os._exit(124)
            signal.signal(signal.SIGALRM, late); signal.alarm(deadline)
        self.w = a_w; self.r = b_r; self.buf = b''; self.id = 0; self.events = []
    def send(self, method, params=None, session=None, timeout=30):
        r = self._send(method, params, session, timeout)
        if method == 'Extensions.loadUnpacked': self._awake(r['id'])
        return r
    def worker(self, ext, limit=20):
        """A session with the extension's worker that answers. Right after a reload the old worker can still be listed: it takes the question and never replies."""
        end = time.time() + limit
        while time.time() < end:
            for t in self._send('Target.getTargets')['targetInfos']:
                if t['type'] != 'service_worker' or ext not in t['url']: continue
                try:
                    s = self._send('Target.attachToTarget', {'targetId': t['targetId'], 'flatten': True})['sessionId']
                    r = self._send('Runtime.evaluate', {'expression': "typeof chrome==='object'&&!!chrome.storage&&chrome.storage.local.get('nx:settings').then(()=>true)", 'awaitPromise': True, 'returnByValue': True}, s, 3)
                    if r.get('result', {}).get('value') is True: return s
                    self._send('Target.detachFromTarget', {'sessionId': s})
                except (RuntimeError, TimeoutError): pass
            time.sleep(0.1)
        raise TimeoutError('the extension\'s worker never answered')
    def _awake(self, ext):      # several browsers starting at once are slow: a fixed pause is no proof that the worker can be spoken to
        try: self._send('Target.detachFromTarget', {'sessionId': self.worker(ext)})
        except TimeoutError: pass      # the script finds out for itself, with its own message
    def _send(self, method, params=None, session=None, timeout=30):
        self.id += 1; mid = self.id
        msg = {'id': mid, 'method': method, 'params': params or {}}
        if session: msg['sessionId'] = session
        os.write(self.w, json.dumps(msg).encode() + b'\0')
        end = time.time() + timeout
        while time.time() < end:
            m = self.read(end - time.time())
            if m is None: continue
            if m.get('id') == mid:
                if 'error' in m: raise RuntimeError(method + ': ' + json.dumps(m['error']))
                return m.get('result', {})
            self.events.append(m)
        raise TimeoutError(method)
    def read(self, timeout):
        while b'\0' not in self.buf:
            rr, _, _ = select.select([self.r], [], [], max(0, min(timeout, 1)))
            if not rr: return None
            d = os.read(self.r, 1 << 20)
            if not d: raise EOFError
            self.buf += d
        line, self.buf = self.buf.split(b'\0', 1)
        return json.loads(line)
    def attach(self, target_id):
        return self.send('Target.attachToTarget', {'targetId': target_id, 'flatten': True})['sessionId']
    def ev(self, session, expr, await_=True):
        r = self.send('Runtime.evaluate', {'expression': expr, 'awaitPromise': await_, 'returnByValue': True}, session)
        if 'exceptionDetails' in r: raise RuntimeError(json.dumps(r['exceptionDetails'])[:400])
        return r['result'].get('value')
    def shot(self, session, path):
        d = self.send('Page.captureScreenshot', {'format': 'png'}, session)['data']
        open(path, 'wb').write(base64.b64decode(d))
    def _kill(self):
        try:
            if self.p.poll() is None: self.p.kill()
        except Exception: pass
    def close(self):
        try: self.send('Browser.close', timeout=5)
        except Exception: pass
        try: self.p.wait(5)
        except Exception: self.p.kill()
