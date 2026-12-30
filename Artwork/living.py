#!/usr/bin/env python3
"""Films the living pictures (NexusExtension/src/ui/stage.js and art-*.js), which only a browser can draw, for the apps.

  python3 -I -B Artwork/living.py [ids...]      e.g. live-popup-harbour. Writes <id>.mp4, <id>-still.avif and <id>-wide.avif next to the
                                                 other artwork of the apps, and Artwork/living.json (the names, for pack.py).

Each picture is filmed in the colours of the theme made for it: eight seconds at fifteen pictures a second, the last one second blended into
the first so the loop has no seam. Then run Artwork/pack.py --list, and Artwork/windows.swift for Windows."""
import http.server, json, os, shutil, subprocess, sys, tempfile, threading, time
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import urlparse, parse_qs
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); OUT = os.path.join(ROOT, 'Shared/Sources/NexusArt/Art')
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.join(ROOT, 'NexusExtension/tests/e2e'))
import cdp
FPS, SECONDS, BLEND, START = 15, 8, 1, 41
SETS = ['popup', 'garden', 'marble', 'glass', 'chart', 'print']
PAGE = '<!doctype html><meta charset=utf-8>' + ''.join(f'<script src="/{p}"></script>' for p in ['src/core/live.js', 'src/ui/stage.js', *[f'src/ui/art-{s}.js' for s in SETS]])
SCRIPT = '''async (want) => {
  const L = NexusLive, paint = Object.fromEntries(L.THEMES.map((t) => [t[5], t[4]])), N = %d, B = %d, F = %d, S = %d;
  const shape = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
  const send = async (c, name, q) => { const b = await new Promise((r) => c.toBlob(r, 'image/jpeg', q)); await fetch('/keep?name=' + name, { method: 'POST', body: b }); };
  const all = L.CATALOG.filter((a) => !want.length || want.includes(a.id)), scale = (w, h) => Math.max(w / 320, h / 200);
  for (const a of all) {
    const p = L.parse(a.id), of = a.collection === 'garden' ? 'nocturne' : a.collection, act = { set: p.set, scene: p.scene, colors: L.COLORS[paint[of] || paint[a.collection]], seed: 0 }, c = shape(800, 320), d = shape(800, 320), g = c.getContext('2d');
    const at = (to, t) => NexusStage.render(to, act, t, 4);
    for (let k = 0; k < N; k++) {
      at(c, S + (k + B) / F);
      if (k >= N - B) { at(d, S + (k - (N - B)) / F); g.setTransform(1, 0, 0, 1, 0, 0); g.globalAlpha = (k - (N - B) + 1) / (B + 1); g.drawImage(d, 0, 0); g.globalAlpha = 1; }
      await send(c, a.id + '/' + String(k).padStart(4, '0'), .97);
    }
    const still = shape(800, 500), wide = shape(1600, 1000); at(still, S); await send(still, a.id + '-still', .97); NexusStage.render(wide, act, S, 5); await send(wide, a.id + '-wide', .97);
  }
  return JSON.stringify({ collections: Object.entries(L.SETS).map(([id, s]) => [id === 'garden' ? 'nocturne' : id, s.name]), art: L.CATALOG.map((a) => [a.id, a.title, a.collection === 'garden' ? 'nocturne' : a.collection, a.tags]) });
}''' % (FPS * SECONDS, FPS * BLEND, FPS, START)
def main():
    want = sys.argv[1:]; tmp = tempfile.mkdtemp(prefix='nexus-living-'); profile = tempfile.mkdtemp(prefix='nexus-page-'); c = None
    class Serve(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *a, **k): super().__init__(*a, directory=os.path.join(ROOT, 'NexusExtension'), **k)
        def log_message(self, *a): pass
        def do_GET(self):
            if self.path != '/': return super().do_GET()
            b = PAGE.encode(); self.send_response(200); self.send_header('Content-Type', 'text/html'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
        def do_POST(self):
            p = os.path.join(tmp, parse_qs(urlparse(self.path).query)['name'][0] + '.jpg'); os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, 'wb').write(self.rfile.read(int(self.headers['Content-Length']))); self.send_response(204); self.end_headers()
    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Serve); threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        os.environ['NEXUS_TEST_DEADLINE'] = '3600'; c = cdp.CDP(profile, []); s = c.attach(c.send('Target.createTarget', {'url': f'http://127.0.0.1:{server.server_port}/'})['targetId'])
        while c.ev(s, 'document.readyState === "complete" && typeof NexusStage') != 'object': time.sleep(.1)
        c.ev(s, f"window.__done = ''; ({SCRIPT})({json.dumps(want)}).then((r) => {{ window.__done = r; }}, (e) => {{ window.__done = 'FAILED ' + e.stack; }}); 1")
        while not (done := c.ev(s, 'window.__done')): time.sleep(1)
        if done.startswith('FAILED'): sys.exit(done)
        json.dump(json.loads(done), open(os.path.join(HERE, 'living.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
        def pack(n):
            i = Image.open(os.path.join(tmp, n)); q = 55 if n.endswith('-still.jpg') else 48
            i.save(os.path.join(OUT, n[:-4] + '.avif'), quality=q, speed=4)
        with ThreadPoolExecutor(3) as pool: list(pool.map(pack, [n for n in os.listdir(tmp) if n.endswith('.jpg')]))
        tool = os.path.join(profile, 'film'); subprocess.run(['xcrun', 'swiftc', '-O', os.path.join(HERE, 'film.swift'), '-o', tool], check=True, stderr=subprocess.DEVNULL); subprocess.run([tool, tmp, OUT], check=True)
    finally:
        if c: c._kill()
        server.shutdown(); shutil.rmtree(tmp, ignore_errors=True); shutil.rmtree(profile, ignore_errors=True)
main()
