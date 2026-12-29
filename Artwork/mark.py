#!/usr/bin/env python3
"""Nexus's mark, once for every product: an N whose right stem is the pin on the day line, with its dot at now. Needs Pillow.
  python3 Artwork/mark.py        writes the icons of the extension, the website, Desk, Windows and Android (the phone's are in icons.py, from the same shapes)"""
import os, subprocess, sys, tempfile
from PIL import Image, ImageDraw
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, R + '/Artwork'); sys.dont_write_bytecode = True
from shapes import DOT, ROUND, SLANT, STEMS, shapes
TOP, FOOT, WHITE, SOFT, NOW = '#6a5cf0', '#3f31bd', '#ffffff', '#cfc8ff', '#ffb02e'
def rgb(h): return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))
def draw(n, ground='tile'):
    """ground: 'tile' a rounded square to the edge, 'mac' with the margin macOS wants, 'full' without corners"""
    k = 4 if n >= 256 else 8; N = n * k; im = Image.new('RGBA', (N, N)); a, b = rgb(TOP), rgb(FOOT)
    g = Image.new('RGB', (1, 256)); [g.putpixel((0, y), tuple(round(a[i] + (b[i] - a[i]) * y / 255) for i in range(3))) for y in range(256)]
    m = 0.09 if ground == 'mac' else 0; box = [N * m, N * m, N * (1 - m) - 1, N * (1 - m) - 1]; mask = Image.new('L', (N, N)); ImageDraw.Draw(mask).rounded_rectangle(box, 0 if ground == 'full' else N * (1 - 2 * m) * .225, 255)
    im.paste(g.resize((N, N)), (0, 0), mask); d = ImageDraw.Draw(im); z = 1.3 if n < 40 else 1.14        # a little larger where there are few points to draw with
    def p(x, y): return tuple(N / 2 + (v - 512) / 1024 * N * (1 - 2 * m) * z for v in (x, y))
    s = N / 1024 * (1 - 2 * m) * z
    d.polygon([p(*q) for q in SLANT], rgb(SOFT if n >= 40 else WHITE))
    for x, y, w, h in STEMS: d.rounded_rectangle([*p(x, y), *p(x + w, y + h)], ROUND * s, rgb(WHITE))
    x, y, r = DOT; r *= 1.12 if n < 40 else 1; d.ellipse([*p(x - r, y - r), *p(x + r, y + r)], rgb(NOW)); return im.resize((n, n), Image.LANCZOS)
def android(name, stems, slant, dot):
    a, b, c = shapes(.0735, 54 - 512 * .0735)
    open(f'{R}/NexusAndroid/app/src/main/res/drawable/{name}.xml', 'w').write('<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">\n' + ''.join(f'    <path android:pathData="{d}" android:fillColor="{f}" />\n' for d, f in ((b, slant), (a, stems), (c, dot))) + '</vector>\n')
if __name__ == '__main__':
    for n in (16, 48, 128): draw(n).save(f'{R}/NexusExtension/icons/icon{n}.png')
    a, b, c = shapes()
    open(R + '/NexusExtension/icons/source.svg', 'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><defs><linearGradient id="g" x2="0" y2="1"><stop stop-color="{TOP}"/><stop offset="1" stop-color="{FOOT}"/></linearGradient></defs><rect width="1024" height="1024" rx="230" fill="url(#g)"/><path d="{b}" fill="{SOFT}"/><path d="{a}" fill="{WHITE}"/><path d="{c}" fill="{NOW}"/></svg>\n')
    draw(192).save(R + '/Website/images/icon.png'); draw(256).save(R + '/NexusWindows/Assets/nexus.png')
    draw(256).save(R + '/NexusWindows/Assets/nexus.ico', sizes=[(n, n) for n in (16, 20, 24, 32, 40, 48, 64, 256)], append_images=[draw(n) for n in (16, 20, 24, 32, 40, 48, 64)])
    draw(1024, 'full').convert('RGB').save(R + '/NexusMobile/App/Assets.xcassets/AppIcon.appiconset/icon.png')
    with tempfile.TemporaryDirectory(suffix='.iconset') as t:
        for n in (16, 32, 128, 256, 512): draw(n, 'mac').save(f'{t}/icon_{n}x{n}.png'); draw(n * 2, 'mac').save(f'{t}/icon_{n}x{n}@2x.png')
        subprocess.run(['iconutil', '-c', 'icns', t, '-o', R + '/NexusDesk/App/Resources/AppIcon.icns'], check=True)
    android('mark', WHITE, SOFT, NOW); android('mark_ink', '#26242F', '#8A8794', '#E8693A'); android('mark_one', WHITE, WHITE, WHITE); android('mark_white', WHITE, '#FFE3D2', WHITE)
