"""The real Chrome and the real Edge of this Windows, the real extension and the built Nexus, on folders made for the test: does schoolwork arrive, and do marks go both ways?
Chrome finds Nexus as it does on a student's computer, through what Nexus wrote into the registry. Only for a machine made for tests (CI): python NexusWindows/browser-test.py <program folder> <pictures folder>"""
import base64, json, os, queue, shutil, sqlite3, subprocess, sys, tempfile, threading, time, msvcrt
HERE, SHOTS = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]); EXE = os.path.join(HERE, 'Nexus.exe'); os.makedirs(SHOTS, exist_ok=True); ID = 'dnbacdgjknkfkiokddeebkfkaeeblbdd'; bad = []
if not os.environ.get('CI'): sys.exit('Only on a machine made for tests: this writes the registry.')
def check(what, ok, detail=''):
    print(('ok    ' if ok else 'FAILS ') + what + ('' if ok else f' -> {str(detail)[:600]}'), flush=True); ok or bad.append(what)
def until(f, limit=40):
    end = time.time() + limit; v = f()
    while not v and time.time() < end: time.sleep(.5); v = f()
    return v
class Browser:
    """Spoken to through two pipes, so no port is open. On Windows the browser is told the handles' numbers."""
    def __init__(self, exe, profile, env):
        a, self.w = os.pipe(); self.r, b = os.pipe(); hs = [msvcrt.get_osfhandle(x) for x in (a, b)]
        for h in hs: os.set_handle_inheritable(h, True)
        si = subprocess.STARTUPINFO(); si.lpAttributeList = {'handle_list': hs}
        self.p = subprocess.Popen([exe, '--headless=new', '--no-first-run', '--no-default-browser-check', '--disable-gpu', '--user-data-dir=' + profile, '--enable-unsafe-extension-debugging', '--remote-debugging-pipe', f'--remote-debugging-io-pipes={hs[0]},{hs[1]}', '--window-size=1300,900', '--host-resolver-rules=MAP test.schoology.com 127.0.0.1', 'about:blank'], startupinfo=si, close_fds=True, env=env)
        os.close(a); os.close(b); self.got = queue.Queue(); self.n = 0; threading.Thread(target=self.listen, daemon=True).start()
    def listen(self):
        rest = b''
        while True:
            try: d = os.read(self.r, 1 << 16)
            except OSError: return
            if not d: return
            *all_, rest = (rest + d).split(b'\0')
            for m in all_: self.got.put(json.loads(m))
    def send(self, method, params=None, session=None, limit=30):
        self.n += 1; me = self.n; m = {'id': me, 'method': method, 'params': params or {}}
        if session: m['sessionId'] = session
        os.write(self.w, json.dumps(m).encode() + b'\0'); end = time.time() + limit
        while time.time() < end:
            try: r = self.got.get(timeout=1)
            except queue.Empty: continue
            if r.get('id') == me:
                if 'error' in r: raise RuntimeError(method + ': ' + json.dumps(r['error']))
                return r.get('result', {})
        raise TimeoutError(method)
    def page(self, url): return self.send('Target.attachToTarget', {'targetId': self.send('Target.createTarget', {'url': url})['targetId'], 'flatten': True})['sessionId']
    def ev(self, s, js):
        r = self.send('Runtime.evaluate', {'expression': js, 'awaitPromise': True, 'returnByValue': True}, s)
        if 'exceptionDetails' in r: raise RuntimeError(json.dumps(r['exceptionDetails'])[:500])
        return r['result'].get('value')
    def close(self):
        try: self.send('Browser.close', limit=5)
        except Exception: pass
        try: self.p.wait(8)
        except Exception: self.p.kill()
def one(name, exe):
    work = tempfile.mkdtemp(prefix='nexus-browser-'); home = work + '\\home'; ext = work + '\\extension'; env = dict(os.environ, NEXUS_HOME=home); app = b = None
    def records(kind):
        import glob
        f = glob.glob(home + '/Accounts/*/nexus.sqlite')
        if not f: return []
        db = sqlite3.connect('file:%s?mode=ro' % f[0].replace('\\', '/'), uri=True)
        try: return [json.loads(x[0]) for x in db.execute('SELECT json FROM records WHERE kind=?', (kind,))]
        except sqlite3.OperationalError: return []
        finally: db.close()
    def done(): return sorted(a['schoologyID'] for a in records('assignment') if a.get('completedAt') is not None)
    try:
        # A headless browser cannot show Chrome's question about the permission: it is given beforehand in this copy. The rest is the extension that comes with the program.
        shutil.copytree(HERE + '/Extension', ext); m = json.load(open(ext + '/manifest.json', encoding='utf-8')); m['permissions'].append('nativeMessaging'); m['optional_permissions'].remove('nativeMessaging'); json.dump(m, open(ext + '/manifest.json', 'w', encoding='utf-8'))
        app = subprocess.Popen([EXE, '--start'], env=env); check(name + ': Nexus opens', until(lambda: os.path.exists(home + '/browser.json') and os.path.exists(home + '/accounts.json')))
        b = Browser(exe, work + '\\profile', env); print('      ', b.send('Browser.getVersion')['product'], flush=True); got = b.send('Extensions.loadUnpacked', {'path': ext})['id']; check(name + ': the extension loads under its own name', got == ID, got); time.sleep(2)
        s = b.page(f'chrome-extension://{ID}/src/popup.html'); time.sleep(2)
        def ask(o): return b.ev(s, f'chrome.runtime.sendMessage({json.dumps(o)})')
        def get(k): return b.ev(s, f'chrome.storage.local.get({json.dumps(k)}).then(r=>r[{json.dumps(k)}]??null)')
        def put(o): b.ev(s, f'chrome.storage.local.set({json.dumps(o)}).then(()=>1)')
        ping = until(lambda: (r := ask({'type': 'native', 'message': {'type': 'ping'}})) and r.get('ok') and r, 20) or ask({'type': 'native', 'message': {'type': 'ping'}}); check(name + ': it reaches Nexus through the registry', bool(ping and ping.get('ok')), ping)
        due = time.strftime('%Y-%m-%dT23:59', time.localtime(time.time() + 3 * 86400)); scope = 'test.schoology.com|12345'; st = get('nx:settings') or {}; st.setdefault('features', {})['desk'] = True; st['onboarded'] = True; st['agreement'] = {'v': 1, 'at': 1}
        put({'nx:settings': st, 'nx:scope': scope, 'origin': 'https://test.schoology.com', 'courses': [{'id': '101', 'name': 'Biology', 'listed': True}], 'items': {i: {'schoologyId': i, 'title': t, 'courseId': '101', 'courseName': 'Biology', 'due': due, 'url': 'https://test.schoology.com/assignment/' + i, 'seenAt': 1} for i, t in (('9001', 'Cell lab'), ('9002', 'Essay draft'), ('9003', 'Größe 日本語'))}})
        sent = ask({'type': 'send', 'ids': ['9001', '9002', '9003'], 'parserVersion': '1', 'complete': True, 'warnings': []}); check(name + ': three pieces of work arrive, letters intact', until(lambda: sorted(a['title'] for a in records('assignment')) == ['Cell lab', 'Essay draft', 'Größe 日本語']), (sent, records('assignment')))
        linked = ask({'type': 'nxDeskSync', 'action': 'link'}); check(name + ': the account is linked', bool(linked and linked.get('ok')) and until(lambda: len(records('syncLink')) == 1), linked)
        ask({'type': 'nxOp', 'name': 'toggleComplete', 'args': {'id': '9001', 'done': True}}); ask({'type': 'nxDeskSync', 'action': 'now'}); check(name + ': a tick in the browser reaches Nexus', until(lambda: done() == ['9001']), done())
        # A tick in Nexus, through the link a reminder's button opens.
        ref = next(a['id'] for a in records('assignment') if a['schoologyID'] == '9002'); subprocess.run([EXE, 'nexus:done?ref=assignment%2F' + ref], env=env, timeout=30); check(name + ': a reminder’s Done reaches the Nexus that runs', until(lambda: done() == ['9001', '9002']), done())
        def back(): ask({'type': 'nxDeskSync', 'action': 'now'}); time.sleep(2); return sorted((get('nx:data:' + scope) or {}).get('completed', {})) == ['9001', '9002']
        check(name + ': and the browser', until(back, 60), get('nx:data:' + scope))
        put({'nx:scope': 'test.schoology.com|999'}); other = ask({'type': 'nxDeskSync', 'action': 'preview'}); check(name + ': another student’s browser is refused', (other or {}).get('code') == 'other-account', other); put({'nx:scope': scope})
        p = b.page(f'chrome-extension://{ID}/src/app/app.html'); time.sleep(3); open(f'{SHOTS}/browser-{name.lower()}.png', 'wb').write(base64.b64decode(b.send('Page.captureScreenshot', {'format': 'png'}, p)['data']))
        check(name + ': nothing is doubled', len(records('assignment')) == 3, len(records('assignment')))
    except Exception as e: check(name + ': the test itself', False, repr(e))
    finally:
        if b: b.close()
        if app: app.kill(); app.wait()
        for _ in range(20):
            shutil.rmtree(work, ignore_errors=True)
            if not os.path.exists(work): break
            time.sleep(.3)
found = 0
for name, places in (('Chrome', [r'%ProgramFiles%\Google\Chrome\Application\chrome.exe', r'%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe']), ('Edge', [r'%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe', r'%ProgramFiles%\Microsoft\Edge\Application\msedge.exe'])):
    exe = next((e for e in map(os.path.expandvars, places) if os.path.exists(e)), None)
    if exe: found += 1; one(name, exe)
    else: check(name + ' is on this machine', False)
subprocess.run([EXE, '--leave']); print(f'{len(bad)} failed'); sys.exit(1 if bad or not found else 0)
