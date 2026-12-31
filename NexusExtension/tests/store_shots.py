#!/usr/bin/env python3
"""Makes the store's pictures from the extension's own code, an invented school and a fixed clock, so a second run gives the same pictures.
Usage: tests/store_shots.py <output-folder>      (Chrome, headless; nothing leaves this Mac)"""
import base64, http.server, json, os, sys, tempfile, threading, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, 'e2e'))
from cdp import CDP
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True); ROOT = os.path.dirname(HERE)
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=ROOT)
    def log_message(self, *a): pass
    def do_GET(self):      # the store's copy, as scripts/package.sh writes it
        if self.path.split('?')[0] != '/src/core/util.js': return super().do_GET()
        t = open(ROOT + '/src/core/util.js', encoding='utf8').read().replace('  const STORE = false;', '  const STORE = true;').encode(); self.send_response(200); self.send_header('Content-Type', 'text/javascript'); self.send_header('Content-Length', str(len(t))); self.end_headers(); self.wfile.write(t)
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
BASE = 'http://127.0.0.1:%d' % srv.server_port
# A Tuesday morning between two classes.
CLOCK = "(()=>{const R=Date,at=new R(2027,1,9,9,24,0).getTime()-R.now();class D extends R{constructor(...a){a.length?super(...a):super(R.now()+at)}static now(){return R.now()+at}}globalThis.Date=D})()"
c = CDP(tempfile.mkdtemp())
def shot(name, url, w=1280, h=800, wait=3.0, act=None, rest=1.2):
    t = c.send('Target.createTarget', {'url': 'about:blank'})['targetId']; s = c.attach(t); c.send('Page.enable', session=s)
    c.send('Page.addScriptToEvaluateOnNewDocument', {'source': CLOCK}, session=s)
    c.send('Emulation.setDeviceMetricsOverride', {'width': w, 'height': h, 'deviceScaleFactor': 1, 'mobile': False}, session=s)
    c.send('Page.navigate', {'url': BASE + url}, session=s); time.sleep(wait)
    if act: c.ev(s, '{' + act + '}'); time.sleep(rest)
    data = c.send('Page.captureScreenshot', {'format': 'png', 'clip': {'x': 0, 'y': 0, 'width': w, 'height': h, 'scale': 1}}, session=s)['data']
    open(os.path.join(OUT, name), 'wb').write(base64.b64decode(data)); print(name, flush=True); c.send('Target.closeTarget', {'targetId': t})
V = '/tests/visual.html?store=1&cal=1&grades=1&mode=redesigned&'
R = "const r=globalThis.__nexusRoots['nexus-ext-workspace'];document.getElementById('header').style.display='none';dispatchEvent(new Event('resize'));"
try:
    shot('1-home.png', V + 'theme=hanami&view=home', act=R)
    shot('2-studio.png', V + 'theme=after-hours&view=home', act=R + "[...r.querySelectorAll('button')].find((b)=>b.textContent.trim()==='Customize').click()", rest=2.5)
    shot('3-grades.png', V + 'theme=nexus-light&view=grades&tab=history&hist=101', act=R)
    shot('4-calendar.png', V + 'theme=northern-lake&view=calendar&calview=week', act=R)
    shot('5-courses.png', V + 'theme=sky-islands&view=courses', act=R)
    # The tiles hold the icon, the name and the extension's own artwork: no Schoology name or mark, and little text, as the store asks.
    TILE = "document.body.innerHTML='';document.body.style.cssText='margin:0;height:100vh;overflow:hidden;background:url(/src/media/art/%s.avif) center/cover';const d=document.createElement('div');d.style.cssText='position:fixed;inset:0;display:flex;align-items:center;justify-content:center;gap:%dpx;background:rgba(10,8,24,.16);color:#fff;text-shadow:0 2px 24px rgba(10,8,40,.55);font:700 %dpx \"Nexus Bricolage\",sans-serif;letter-spacing:-.03em';d.innerHTML='<img src=/icons/icon128.png width=%d height=%d>Nexus';const f=new FontFace('Nexus Bricolage','url(/src/media/type/bricolage-grotesque.woff2)',{weight:'200 800'});f.load().then(()=>{document.fonts.add(f);document.body.append(d)})"
    shot('tile-small.png', '/tests/blank.html', 440, 280, .6, TILE % ('hanami-wide', 18, 64, 76, 76))
    shot('tile-marquee.png', '/tests/blank.html', 1400, 560, .6, TILE % ('hanami-wide', 44, 160, 184, 184))
    from PIL import Image      # the store wants 24-bit PNG without transparency
    for f in sorted(os.listdir(OUT)):
        if f.endswith('.png'): im = Image.open(os.path.join(OUT, f)).convert('RGB'); im.save(os.path.join(OUT, f), optimize=True); print(f, im.size)
finally: c.close(); srv.shutdown()
