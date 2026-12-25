#!/usr/bin/env python3
"""Draws the artwork and packs it for every product. Needs a Mac (Metal) and Pillow with AVIF.

  python3 -I Artwork/pack.py [scene ids...]      writes NexusExtension/src/media/art/<id>.avif (moving), <id>-still.avif, <id>-wide.avif (behind pages)
  python3 -I Artwork/pack.py --list              only the generated lists
  python3 -I Artwork/pack.py --native [ids...]   only the apps' copies in Shared/Sources/NexusArt/Art, from what is already packed: films the hardware plays, and the stills

The loop has no seam: the step from the last picture to the first may not be larger than the largest step inside it."""
import glob, json, os, shutil, subprocess, sys, tempfile
from PIL import Image, ImageChops, ImageStat
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); OUT = os.path.join(ROOT, 'NexusExtension/src/media/art')
C = json.load(open(os.path.join(HERE, 'catalog.json'), encoding='utf-8')); FRAMES, MS = 60, 67
def lists():
    rows = [dict(id='art-' + i, name=i, title=t, category=dict(C['collections'])[c], collection=c, tags=g, pixel=c == 'pixel') for i, t, c, g in C['art']]
    js = '// Made by Artwork/pack.py from Artwork/catalog.json. Change that, not this.\n(function (root) {\n  root.NexusArtList = { collections: %s,\n    art: [\n%s\n    ] };\n})(globalThis);\n' % (
        json.dumps(C['collections'], ensure_ascii=False), ',\n'.join('      ' + json.dumps({k: v for k, v in r.items() if v is not False}, ensure_ascii=False) for r in rows))
    open(os.path.join(ROOT, 'NexusExtension/src/core/art-list.js'), 'w', encoding='utf-8').write(js)
    q = lambda s: json.dumps(s, ensure_ascii=False)
    sw = '// Made by Artwork/pack.py from Artwork/catalog.json. Change that, not this.\n\n/// One picture of the library: `lib:art-<name>` on a course.\npublic struct ArtItem: Identifiable, Hashable, Sendable { public var name: String, title: String, collection: String, tags: String; public var id: String { "art-" + name }; public var isPixel: Bool { collection == "pixel" } }\n\npublic enum ArtLibrary {\n    public static let collections: [(id: String, name: String)] = [%s]\n    public static let all: [ArtItem] = [\n%s\n    ]\n}\n' % (
        ', '.join('(%s, %s)' % (q(a), q(b)) for a, b in C['collections']), ',\n'.join('        ArtItem(name: %s, title: %s, collection: %s, tags: %s)' % (q(r['name']), q(r['title']), q(r['collection']), q(r['tags'])) for r in rows))
    open(os.path.join(ROOT, 'Shared/Sources/NexusCore/Theme/ArtLibrary.swift'), 'w', encoding='utf-8').write(sw)
def step(a, b): return sum(ImageStat.Stat(ImageChops.difference(a, b)).mean)
def native(want):
    to = os.path.join(ROOT, 'Shared/Sources/NexusArt/Art'); os.makedirs(to, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        tool = os.path.join(tmp, 'film'); subprocess.run(['xcrun', 'swiftc', '-O', os.path.join(HERE, 'film.swift'), '-o', tool], check=True, stderr=subprocess.DEVNULL); subprocess.run([tool, OUT, to, *want], check=True)
    for i, *_ in C['art']:
        for s in ('-still.avif', '-wide.avif'):
            if not want or i in want: shutil.copyfile(os.path.join(OUT, i + s), os.path.join(to, i + s))
def main():
    lists()
    if '--native' in sys.argv: return native([a for a in sys.argv[1:] if a != '--native'])
    if '--list' in sys.argv: return
    want = sys.argv[1:]; os.makedirs(OUT, exist_ok=True); bad = 0
    with tempfile.TemporaryDirectory() as tmp:
        tool = os.path.join(tmp, 'render'); subprocess.run(['xcrun', 'swiftc', '-O', os.path.join(HERE, 'render.swift'), '-o', tool], check=True)
        for i, _, c, _ in C['art']:
            if want and i not in want: continue
            n, px = i.replace('-', '_'), c == 'pixel'; env = dict(os.environ, ART=HERE)
            def draw(w, h, f, s, **e): d = tempfile.mkdtemp(dir=tmp); subprocess.run([tool, d, str(w), str(h), str(f), str(s), n], check=True, env=dict(env, **e), stdout=subprocess.DEVNULL); return [Image.open(x).convert('RGB') for x in sorted(glob.glob(d + '/*.png'))]
            fr = draw(200, 80, FRAMES, 1) if px else draw(800, 320, FRAMES, 3)
            inside = max(step(a, b) for a, b in zip(fr, fr[1:])); seam = step(fr[-1], fr[0]); ok = seam <= inside * 1.15 + 0.15; bad += not ok
            kw = dict(quality=88, subsampling='4:4:4', speed=3) if px else dict(quality=46, speed=3); p = os.path.join(OUT, i)
            fr[0].save(p + '.avif', save_all=True, append_images=fr[1:], duration=MS, loop=0, **kw); fr[0].save(p + '-still.avif', **dict(kw, quality=88 if px else 55))
            wide = draw(320, 200, 1, 1)[0] if px else draw(1600, 1000, 1, 3)[0]; wide.save(p + '-wide.avif', **dict(kw, quality=88 if px else 48))
            print(f"{i:16} {'ok  ' if ok else 'SEAM'} step {inside:5.2f} seam {seam:5.2f}  {' '.join(str(os.path.getsize(p + s) // 1024) + ' KB' for s in ('.avif', '-still.avif', '-wide.avif'))}", flush=True)
    native(want)
    sys.exit(1 if bad else 0)
main()
