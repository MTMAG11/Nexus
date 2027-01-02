import json, os, re, subprocess, sys, time, tempfile, base64, select, shutil, atexit, signal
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
        self.w = a_w; self.r = b_r; self.buf = b''; self.id = 0; self.events = []; self.watched = set(); self.worlds = set()
    vouch = False      # True in scripts without a pretend Schoology: what the school would have said of the stored account just before one of Nexus's own pages opens (guard.js)
    def vouched(self, ext, scope=None):
        self._send('Runtime.evaluate', {'awaitPromise': True, 'expression': "chrome.storage.local.get('nx:scope').then((r)=>{const [h,i]=(" + json.dumps(scope) + "||r['nx:scope']||'|').split('|');return h&&chrome.storage.session.set({'nx:said':{[h]:{id:i,at:Date.now()}}})})"}, self.worker(ext))
    def send(self, method, params=None, session=None, timeout=30):
        if self.vouch and method in ('Target.createTarget', 'Page.navigate') and '/src/' in params['url'] and params['url'].startswith('chrome-extension://'): self.ownpage = params['url'].split('/')[2]; self.vouched(self.ownpage)
        elif self.vouch and method == 'Page.reload' and getattr(self, 'ownpage', None): self.vouched(self.ownpage)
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
                    r = self._send('Runtime.evaluate', {'expression': "typeof chrome==='object'&&!!chrome.storage&&chrome.storage.local.get('nx:settings').then(()=>true,(e)=>!!e.atrest)", 'awaitPromise': True, 'returnByValue': True}, s, 3)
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
    # The workspace, search, notes and the welcome are frames of the extension's own and everything else of Nexus sits in closed roots, so a page's script sees
    # none of it. The tests look from where the extension does: `document.getElementById('nexus-ext-…').shadowRoot` is answered in the frame, or in the
    # extension's own world on the page. ev(..., raw=True) stays in the page's world, as a page's script would.
    FRAMED = r"document\.getElementById\('nexus-ext-(workspace|palette|welcome)'\)\??\.shadowRoot"
    CLOSED = r"document\.getElementById\('(nexus-ext-(?:rail|launcher|chrome|pill|clash))'\)\??\.shadowRoot"
    def frame(self, session, kind):
        if session not in self.watched:
            self.watched.add(session); self.send('Target.setAutoAttach', {'autoAttach': True, 'waitForDebuggerOnStart': False, 'flatten': True}, session)
        self.send('Runtime.evaluate', {'expression': '1'}, session)      # what happened since is only heard while asking
        gone = {e['params']['sessionId'] for e in self.events if e.get('method') == 'Target.detachedFromTarget'}
        for e in reversed(self.events):
            if e.get('method') != 'Target.attachedToTarget' or e.get('sessionId') != session or e['params']['targetInfo']['type'] != 'iframe': continue
            sid = e['params']['sessionId']
            if sid in gone: continue
            try: r = self._send('Runtime.evaluate', {'expression': "(document.getElementById('nexus-frame')||{}).className", 'returnByValue': True}, sid, 5)
            except (RuntimeError, TimeoutError): continue
            if ('frame-' + kind) in str(r.get('result', {}).get('value')): return sid
        return None
    def world(self, session):
        if session not in self.worlds: self.worlds.add(session); self.send('Runtime.enable', session=session)
        self.send('Runtime.evaluate', {'expression': '1'}, session); found = None
        for e in self.events:
            if e.get('sessionId') != session: continue
            if e.get('method') == 'Runtime.executionContextsCleared': found = None
            if e.get('method') == 'Runtime.executionContextCreated' and e['params']['context']['origin'].startswith('chrome-extension://') and e['params']['context'].get('auxData', {}).get('type') == 'isolated': found = e['params']['context']['id']
        return found
    def press(self, session, key, code=0, modifiers=0):      # a key as a student presses it: a page's script cannot make one
        for t in ('keyDown', 'keyUp'): self.send('Input.dispatchKeyEvent', {'type': t, 'key': key, 'code': 'Key' + key.upper() if len(key) == 1 else key, 'windowsVirtualKeyCode': code or ord(key.upper()[0]), 'modifiers': modifiers}, session)
    def ev(self, session, expr, await_=True, raw=False):
        where = {}
        if not raw and (m := re.search(self.FRAMED, expr)):
            if re.search(self.CLOSED, expr): raise RuntimeError('one question about a frame and the page: ask twice')
            sid = self.frame(session, m.group(1)); expr = re.sub('(%s)(\\??\\.)textContent' % self.FRAMED, r'\1\3body.textContent', expr) if sid else expr      # a document has no words of its own, its body does
            expr = re.sub(self.FRAMED, 'document' if sid else 'undefined', expr); session = sid or session
        elif not raw and re.search(self.CLOSED, expr):
            ctx = self.world(session); expr = re.sub(self.CLOSED, lambda m: "(document.getElementById('%s')?globalThis.__nexusRoots?.['%s']:null)" % (m.group(1), m.group(1)), expr); where = {'contextId': ctx} if ctx else {}
        r = self.send('Runtime.evaluate', {'expression': expr, 'awaitPromise': await_, 'returnByValue': True, **where}, session)
        if 'exceptionDetails' in r: raise RuntimeError(json.dumps(r['exceptionDetails'])[:400])
        return r['result'].get('value')
    def shot(self, session, path):
        if os.path.realpath(os.path.dirname(path) or '.') == os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')): return      # never into the folder Chrome loads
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
