#!/usr/bin/env python3
"""Real check of Nexus Desk's Chrome profile routing, on an isolated Chrome (its own --user-data-dir, mock keychain) and a private
copy of the Debug app with its own bundle id and empty data. The student's Chrome, profiles and Nexus Desk are never touched.
Opens windows on screen for about a minute. Run after a Debug build: scripts/test-browser-routing.py"""
import base64, http.server, json, os, shutil, signal, socket, struct, subprocess, sys, tempfile, threading, time, urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
BUILT = os.path.join(ROOT, 'build/DerivedData/Build/Products/Debug/Nexus Desk Dev.app')
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
ID = 'com.nexusdesk.app.routetest'
FLAGS = ['--use-mock-keychain', '--no-first-run', '--no-default-browser-check', '--remote-debugging-port=0', '--remote-allow-origins=*']
results = []

def check(name, ok, detail=''):
    results.append(bool(ok)); print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ' -> %s' % (detail,)), flush=True)

class CDP:
    def __init__(self, udd):
        for _ in range(60):
            try:
                port = open(udd + '/DevToolsActivePort').read().split()[0]
                url = json.load(urllib.request.urlopen('http://127.0.0.1:%s/json/version' % port))['webSocketDebuggerUrl']; break
            except Exception: time.sleep(0.5)
        else: raise SystemExit('the isolated Chrome did not start')
        hostport, path = url[5:].split('/', 1); host, port = hostport.split(':')
        self.s = socket.create_connection((host, int(port)), timeout=20); self.n = 0
        key = base64.b64encode(os.urandom(16)).decode()
        self.s.sendall(('GET /%s HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n\r\n' % (path, hostport, key)).encode())
        head = b''
        while b'\r\n\r\n' not in head: head += self.s.recv(1)
    def read(self, n):
        b = b''
        while len(b) < n: b += self.s.recv(n - len(b))
        return b
    def call(self, method, **params):
        self.n += 1; data = json.dumps({'id': self.n, 'method': method, 'params': params}).encode(); mask = os.urandom(4)
        head = bytes([0x81, 0x80 | len(data)]) if len(data) < 126 else bytes([0x81, 0xfe]) + struct.pack('>H', len(data))
        self.s.sendall(head + mask + bytes(c ^ mask[i % 4] for i, c in enumerate(data)))
        while True:
            _, b = self.read(2); size = b & 127
            if size == 126: size = struct.unpack('>H', self.read(2))[0]
            elif size == 127: size = struct.unpack('>Q', self.read(8))[0]
            reply = json.loads(self.read(size))
            if reply.get('id') == self.n: return reply.get('result', {})
    def pages(self):
        """url -> (profile context, window)"""
        out = {}
        for t in self.call('Target.getTargets')['targetInfos']:
            if t['type'] == 'page':
                out[t['url']] = (t['browserContextId'], self.call('Browser.getWindowForTarget', targetId=t['targetId']).get('windowId'))
        return out

def mine(pattern):
    return [int(x) for x in subprocess.run(['pgrep', '-f', pattern], capture_output=True, text=True).stdout.split()]
def stop(pattern):
    for pid in mine(pattern):
        try: os.kill(pid, signal.SIGTERM)
        except ProcessLookupError: pass
    for _ in range(40):
        if not mine(pattern): return
        time.sleep(0.25)

if not os.path.isdir(BUILT): sys.exit('Build the Debug app first (scripts/run-dev.sh or xcodebuild -configuration Debug).')
work = os.path.realpath(tempfile.mkdtemp(prefix='nexus-route-'))
udd, app, home = work + '/chrome', work + '/RouteTest.app', work + '/data'
binary = app + '/Contents/MacOS/'
os.makedirs(home)
shutil.copytree(BUILT, app, symlinks=True)
subprocess.run(['/usr/libexec/PlistBuddy', '-c', 'Set :CFBundleIdentifier ' + ID, app + '/Contents/Info.plist'], check=True)
subprocess.run(['codesign', '--force', '--deep', '--sign', '-', app], check=True, capture_output=True)
subprocess.run(['defaults', 'delete', ID], capture_output=True)

def chrome(profile, url):
    subprocess.Popen([CHROME, '--user-data-dir=' + udd] + FLAGS + ['--profile-directory=' + profile, url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(4)
def desk(link):
    stop(binary)
    subprocess.run(['open', '-n', '--env', 'NEXUSDESK_HOME=' + home, '--env', 'NEXUSDESK_DEMO=1', '--env', 'NEXUSDESK_CHROME_USERDATA=' + udd,
                    '--env', 'NEXUSDESK_CHROME_ARGS=' + ' '.join(FLAGS), '--env', 'NEXUSDESK_OPEN_URL=' + link, app], check=True)
    time.sleep(8)
class Pages(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.send_header('Content-Type', 'text/plain'); self.end_headers(); self.wfile.write(b'nexus routing test')
    def log_message(self, *a): pass
server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Pages)
threading.Thread(target=server.serve_forever, daemon=True).start()
# Only web addresses are routed, so the test pages are real (local) ones.
def page(name): return 'http://127.0.0.1:%d/%s' % (server.server_address[1], name)

try:
    chrome('Default', page('personal'))
    c = CDP(udd)
    def wait(url):
        for _ in range(40):
            now = c.pages()
            if url in now: return now
            time.sleep(0.5)
        raise SystemExit('the isolated Chrome never showed %s: %s' % (url, list(c.pages())))
    wait(page('personal'))
    chrome('Profile 1', page('school'))
    start = wait(page('school'))
    personal, school = start[page('personal')], start[page('school')]
    check('the test Chrome has two separate profiles', personal[0] != school[0], start)
    for _ in range(60):      # Chrome writes its profile list a little after making a profile
        names = json.load(open(udd + '/Local State'))['profile']['info_cache']
        if 'Profile 1' in names: break
        time.sleep(1)
    subprocess.run(['defaults', 'write', ID, 'browserProfileDirectory', 'Profile 1'], check=True)
    subprocess.run(['defaults', 'write', ID, 'browserProfileName', names['Profile 1']['name']], check=True)

    chrome('Default', page('personal-again'))      # the other profile's window is now the active one
    desk(page('assignment'))
    got = c.pages().get(page('assignment'))
    check('a link opens in the chosen profile while another profile is active', got and got[0] == school[0], (got, school))
    check('in that profile’s existing window', got and got[1] == school[1], (got, school))

    for t in c.call('Target.getTargets')['targetInfos']:
        if t['type'] == 'page' and t['browserContextId'] == school[0]: c.call('Target.closeTarget', targetId=t['targetId'])
    time.sleep(2)
    desk(page('course'))      # the choice was stored, not passed in: it survives a restart
    got = c.pages().get(page('course'))
    check('with no window for that profile, a new one opens in it (and the choice survived a restart)', got and got[0] != personal[0] and got[1] != personal[1], (got, personal))

    stop('user-data-dir=' + udd); os.remove(udd + '/DevToolsActivePort')
    desk(page('cold'))
    c = CDP(udd)
    time.sleep(2)
    state = json.load(open(udd + '/Local State'))['profile']
    pages = c.pages()
    check('with Chrome closed, it starts and shows the link', page('cold') in pages, pages)
    chrome('Profile 1', page('school-check'))
    after = c.pages()
    check('and the link is in the chosen profile', page('school-check') in after and after.get(page('cold'), (None,))[0] == after[page('school-check')][0], after)

    before = set(c.pages())
    subprocess.run(['defaults', 'write', ID, 'browserProfileDirectory', 'Profile 9'], check=True)
    desk(page('deleted'))
    check('a missing profile opens nothing in any profile (Nexus asks instead)', set(c.pages()) == before, set(c.pages()) - before)
    check('and Chrome was not made to create it', 'Profile 9' not in json.load(open(udd + '/Local State'))['profile']['info_cache'] and not os.path.exists(udd + '/Profile 9'))

    subprocess.run(['defaults', 'write', ID, 'browserProfileDirectory', 'Profile 1'], check=True)
    subprocess.run(['defaults', 'write', ID, 'browserProfileName', 'A name it no longer has'], check=True)
    desk(page('renamed'))
    check('a profile that cannot be recognised is not assumed', page('renamed') not in c.pages(), list(c.pages()))
finally:
    stop(binary)
    stop('user-data-dir=' + udd)
    subprocess.run(['defaults', 'delete', ID], capture_output=True)
    shutil.rmtree(work, ignore_errors=True)
print('RESULT: %d checks, %d failures' % (len(results), results.count(False)))
sys.exit(1 if results.count(False) or not results else 0)
