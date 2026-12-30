"""Woodblock prints that move (prints.json says where each comes from). The print is never redrawn: water and clouds are the print itself, bent a little where the marked
part is; rain and snow are laid over it in the print's own colors. pack.py calls film() and wide(); it needs Pillow and numpy.
Everything returns to where it began: every motion goes round a whole number of times in one loop."""
import hashlib, json, os, urllib.request
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__)); C = json.load(open(os.path.join(HERE, 'prints.json'), encoding='utf-8')); KEEP = os.path.join(os.path.expanduser('~/Library/Caches/NexusArtwork'))
W, H, N, MS, TAU = 800, 320, 60, 100, 2 * np.pi
# id: film crop (left, top, right as parts of the scan; the height follows), crop behind pages, what moves
PLAN = {
    'red-fuji': ((.02, .105, .975), (.02, .03, .975)), 'night-rain': ((.055, .345, .94), (.055, .09, .94)), 'evening-snow': ((.045, .275, .955), (.045, .08, .955)), 'moon-bridge': ((.02, .065, .98), (.02, .03, .98)),
    'whirlpools': ((.025, .19, .955), (.18, .06, .955)), 'white-sails': ((.065, .17, .93), (.065, .11, .93)), 'storm-below': ((.03, .10, .975), (.03, .04, .975)), 'sudden-shower': ((.05, .17, .93), (.05, .09, .93)) }
def scan(i):
    p = C['prints'][i]; os.makedirs(KEEP, exist_ok=True); f = os.path.join(KEEP, i + '.jpg')
    if not os.path.exists(f):
        o = json.load(urllib.request.urlopen('https://openaccess-api.clevelandart.org/api/artworks/' + p['number'], timeout=60))['data']
        if o['share_license_status'] != 'CC0': raise SystemExit(i + ': the museum no longer calls this CC0')
        open(f, 'wb').write(urllib.request.urlopen(o['images']['print']['url'], timeout=120).read())
    if p.get('sha256') and hashlib.sha256(open(f, 'rb').read()).hexdigest() != p['sha256']: raise SystemExit(i + ': not the scan the crop was made for')
    return Image.open(f).convert('RGB')
def cut(i, which, w, h):
    m = scan(i); l, t, r = PLAN[i][which]; x0, x1 = l * m.width, r * m.width; y0 = t * m.height; y1 = y0 + (x1 - x0) * h / w
    if y1 > m.height * .985: y0 -= y1 - m.height * .985; y1 = m.height * .985
    return m.resize((w, h), Image.LANCZOS, (x0, y0, x1, y1)).filter(ImageFilter.UnsharpMask(1.1, 45, 2))
def wide(i): return cut(i, 1, 1600, 1000)
def soft(a, r): return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(r)), float) / 255
def poly(*pts): m = Image.new('L', (W, H)); ImageDraw.Draw(m).polygon([(x * W, y * H) for x, y in pts], fill=255); return np.asarray(m, float) / 255
Y, X = np.mgrid[0:H, 0:W].astype(float)
def bend(a, dx, dy):
    x, y = np.clip(X + dx, 0, W - 1.001), np.clip(Y + dy, 0, H - 1.001); x0, y0 = x.astype(int), y.astype(int); fx, fy = (x - x0)[..., None], (y - y0)[..., None]
    return (a[y0, x0] * (1 - fx) + a[y0, x0 + 1] * fx) * (1 - fy) + (a[y0 + 1, x0] * (1 - fx) + a[y0 + 1, x0 + 1] * fx) * fy
def ripple(m, t, size=1.6, long=26): d = np.sin(TAU * (Y / long - t) + X / 70) + .6 * np.sin(TAU * (Y / (long * .55) - 2 * t) - X / 43); return m * size * d, m * size * .35 * np.sin(TAU * (X / 90 + t) + Y / 19)
def streaks(rng, n, lean, length, turns, bright):      # x0, y0, how often it falls through the picture in a loop, length, strength
    return [(rng.uniform(-.2 * W, 1.2 * W), rng.uniform(0, 1), int(rng.integers(turns[0], turns[1] + 1)), rng.uniform(*length), rng.uniform(*bright), lean) for _ in range(n)]
def rain(a, drops, t, color, mask=None):
    s = 2; m = Image.new('L', (W * s, H * s)); d = ImageDraw.Draw(m); high = H + 160
    for x, y, k, l, b, lean in drops:
        q = ((y + k * t) % 1) * high - 80; x1 = x - lean * q; d.line([(x1 * s, q * s), ((x1 + lean * l) * s, (q - l) * s)], fill=int(255 * b), width=2)
    v = np.asarray(m.resize((W, H), Image.LANCZOS), float) / 255
    if mask is not None: v = v * mask
    return a * (1 - v[..., None]) + np.array(color, float) * v[..., None]
def snow(a, flakes, t):
    s = 2; m = Image.new('L', (W * s, H * s)); d = ImageDraw.Draw(m)
    for x, y, k, r, b, p in flakes:
        q = ((y + k * t) % 1) * (H + 20) - 10; u = x + 7 * np.sin(TAU * (t + p)) + 3 * np.sin(TAU * (2 * t + p * 3)); d.ellipse([(u - r) * s, (q - r) * s, (u + r) * s, (q + r) * s], fill=int(255 * b))
    v = (np.asarray(m.resize((W, H), Image.LANCZOS), float) / 255)[..., None]; return a * (1 - v) + np.array([250, 248, 240.]) * v
def film(i):
    a = np.asarray(cut(i, 0, W, H), float); rng = np.random.default_rng(int(hashlib.sha256(i.encode()).hexdigest()[:8], 16)); r, g, b = a[..., 0], a[..., 1], a[..., 2]; light = a.mean(2)
    still = lambda m, grow, by: soft(m * (1 - soft((np.asarray(Image.fromarray((by * 255).astype('uint8')).filter(ImageFilter.MaxFilter(grow)), float) / 255), 2.2)), 2)      # what stands in the water stays still, and the water beside it moves less
    one = {}
    def red_fuji(t):
        m = one.setdefault('m', soft(poly((0, 0), (1, 0), (1, .52), (.86, .26), (.775, .10), (.715, .10), (.62, .28), (.5, .50), (.36, .68), (.2, .80), (0, .90)), 12) * (1 - soft(poly((0, 0), (.145, 0), (.145, .46), (0, .46)), 7))); w = 2 * np.pi * Y / 150
        return bend(a, m * (6.5 * np.sin(TAU * t + w) + 2 * np.sin(TAU * 2 * t - w * 2.3)), m * .5 * np.sin(TAU * t + X / 60))
    def night_rain(t):
        if not one: one['m'] = still(poly((0, .60), (.22, .60), (.27, .93), (.8, 1), (0, 1)), 5, ((r > b + 6) | (light > 150)).astype(float)); one['d'] = streaks(rng, 150, .02, (26, 70), (3, 5), (.10, .34)); one['k'] = streaks(rng, 70, .02, (20, 60), (4, 6), (.10, .26))
        q = bend(a, *ripple(one['m'], t, 1.5, 22)); return rain(rain(q, one['d'], t, (226, 220, 208)), one['k'], t, (52, 48, 52))
    def evening_snow(t):
        f = one.setdefault('f', [(rng.uniform(0, W), rng.uniform(0, 1), int(k), rad, br, rng.uniform(0, 1)) for k, rad, br, n in ((1, 1.0, .75, 120), (1, 1.5, .9, 60), (2, 2.0, .95, 34)) for _ in range(n)]); return snow(a, f, t)
    def moon_bridge(t):
        if not one:
            one['m'] = still(poly((0, .74), (.55, .70), (.56, 1), (0, 1)), 7, (light < 78).astype(float)); one['g'] = np.exp(-(((X / W - .352) * W) ** 2 + ((Y / H - .10) * H) ** 2) / (2 * 74 ** 2))
        q = bend(a, *ripple(one['m'], t, 1.9, 24)); return q + (one['g'] * (9 + 9 * np.sin(TAU * t)))[..., None] * np.array([1, .97, .82])
    def whirlpools(t):
        m = one.setdefault('m', still(poly((0, .33), (1, .30), (1, 1), (0, 1)), 9, ((r > b + 26) & (light < 165) | (light < 70)).astype(float)))
        return bend(a, m * (3.2 * np.sin(TAU * (Y / 60 - t) + X / 95) + 1.4 * np.sin(TAU * (Y / 28 - 2 * t) - X / 60)), m * 1.7 * np.sin(TAU * (X / 130 + t) + Y / 34))
    def white_sails(t):
        m = one.setdefault('m', still(poly((0, .74), (.2, .68), (1, .655), (1, 1), (0, 1)), 7, ((b < r + 22) | (light < 46)).astype(float))); return bend(a, *ripple(m, t, 2.1, 20))
    def storm_below(t):
        # The bolt itself lies below this crop; behind pages it is seen, and stands still there.
        m = one.setdefault('m', soft(poly((.0, .36), (.13, .33), (.40, .38), (.27, .62), (0, .86)), 9) + soft(poly((.80, .30), (1, .20), (1, .52), (.90, .44)), 9))
        return bend(a, m * (4.2 * np.sin(TAU * t + Y / 40) + 1.2 * np.sin(TAU * 2 * t - Y / 23)), m * 1.4 * np.sin(TAU * t + X / 50))
    def sudden_shower(t):
        if not one: one['d'] = streaks(rng, 130, .36, (34, 90), (3, 5), (.10, .36)); one['m'] = soft(poly((.30, 0), (1, 0), (1, .60), (.66, .50), (.40, .28)), 14)
        q = bend(a, one['m'] * 2.4 * np.sin(TAU * t + X / 48 + Y / 60), one['m'] * 1.3 * np.sin(TAU * t + X / 48)); return rain(q, one['d'], t, (232, 226, 208))
    fn = locals()[i.replace('-', '_')]; return [Image.fromarray(np.clip(fn(k / N), 0, 255).astype('uint8')) for k in range(N)]
