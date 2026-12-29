"""A small painter for detailed pixel scenes: things are painted matte, lights are painted apart, and the light then falls on whatever is near it
before the picture is brought down to a few dozen colours. Every shape here is placed by hand or grown from a seed; nothing is traced or copied.

Coordinates: x from the left, y up from the bottom edge, so a taller picture (the wide one behind pages) only gains sky."""
import numpy as np
from PIL import Image
BAYER = np.array([[0, 32, 8, 40, 2, 34, 10, 42], [48, 16, 56, 24, 50, 18, 58, 26], [12, 44, 4, 36, 14, 46, 6, 38], [60, 28, 52, 20, 62, 30, 54, 22],
                  [3, 35, 11, 43, 1, 33, 9, 41], [51, 19, 59, 27, 49, 17, 57, 25], [15, 47, 7, 39, 13, 45, 5, 37], [63, 31, 55, 23, 61, 29, 53, 21]]) / 64 - .5
def rgb(h): return (np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255) ** 2.2
def mix(a, b, t): return rgb(a) * (1 - t) + rgb(b) * t
def _blur1(a, r, axis):
    n = 2 * r + 1; pad = [(0, 0)] * a.ndim; pad[axis] = (r + 1, r); c = np.cumsum(np.pad(a, pad, mode='edge'), axis=axis); m = a.shape[axis]
    return (np.take(c, range(n, n + m), axis) - np.take(c, range(0, m), axis)) / n
def blur(a, r):
    for _ in range(2): a = _blur1(_blur1(a, r, 0), r, 1)
    return a

class Scene:
    def __init__(s, w, h, t): s.w, s.h, s.t = w, h, t; s.C = np.zeros((h, w, 3)); s.L = np.zeros((h, w, 3)); s.air = np.zeros((h, w, 3)); s.Y, s.X = np.mgrid[h - 1:-1:-1, 0:w]
    def rng(s, seed): return np.random.default_rng(seed)
    def beat(s, n, k=0): return int(s.t * n + k + 1e-6)            # which of n equal steps of the loop this is
    # ---- matte
    def paint(s, m, col):
        col = rgb(col) if isinstance(col, str) else np.asarray(col); s.C[m] = col[m] if col.ndim == 3 else col; s.L[m] = 0; s.air[m] *= 0
        if hasattr(s, 'over'): s.over[m] = 0
    def rect(s, x, y, w, h, col): s.paint(s.box(x, y, w, h), col)
    def box(s, x, y, w, h): return (s.X >= x) & (s.X < x + w) & (s.Y >= y) & (s.Y < y + h)
    def shade(s, m, k): s.C[m] *= k
    def sky(s, stops, top=None):
        v = s.Y / (top or s.h); i = np.clip(v, 0, .999) * (len(stops) - 1); a = i.astype(int); f = (i - a)[..., None]; P = np.array([rgb(c) for c in stops]); s.C[:] = P[a] * (1 - f) + P[np.minimum(a + 1, len(stops) - 1)] * f
    def line(s, x0, y0, x1, y1, col, sag=0, light=0):
        n = int(max(abs(x1 - x0), abs(y1 - y0))) * 2 + 2; u = np.linspace(0, 1, n); x = np.round(x0 + (x1 - x0) * u).astype(int); y = np.round(y0 + (y1 - y0) * u - 4 * sag * u * (1 - u)).astype(int)
        ok = (x >= 0) & (x < s.w) & (y >= 0) & (y < s.h); (s.L if light else s.C)[s.h - 1 - y[ok], x[ok]] = rgb(col) * (light or 1)
        if not light: s.L[s.h - 1 - y[ok], x[ok]] = 0
    def art(s, x, y, rows, key, glow=(), rim=None):
        """A small drawing in letters, its lower left corner at x, y. '.' is nothing; letters in `glow` shine."""
        for j, row in enumerate(reversed(rows)):
            for i, ch in enumerate(row):
                if ch in key and 0 <= x + i < s.w and 0 <= y + j < s.h:
                    p = (s.h - 1 - y - j, x + i); c = rgb(key[ch]); s.C[p] = 0 if ch in glow else c; s.L[p] = c * 1.6 if ch in glow else 0
                    if rim and ch not in glow and (j + 1 == len(rows) or rows[len(rows) - 2 - j][i:i + 1] in ('.', '') or i == 0 or row[i - 1] == '.'): s.C[p] = rgb(rim)
    # ---- light
    def lamp(s, x, y, w, h, col, k=1.6): m = s.box(x, y, w, h); s.C[m] = 0; s.L[m] = rgb(col) * k
    def haze(s, x, y, rx, ry, col, k): s.air += (np.exp(-((s.X - x) / rx) ** 2 - ((s.Y - y) / ry) ** 2) * k)[..., None] * rgb(col)
    # ---- the city
    def tower(s, x, w, h, col, seed, lit=.25, cols=('#7ad7ff', '#ff5fb4', '#8a6bff', '#ffc27a'), step=(4, 5), win=(2, 2), base=0, glow=.55, edge=None, live=True, roof=True):
        r = s.rng(seed); c = rgb(col); s.rect(x, base, w, h - base, col); m = s.box(x, base, w, h - base); s.C[m] *= (.82 + .18 * ((s.Y[m] % step[1]) != 0))[..., None]
        s.rect(x, base, 1, h - base, c * 1.9); s.rect(x + w - 2, base, 2, h - base, c * .45)
        if r.random() < .5 and w > 14: k = x + 3 + int(r.integers(0, w - 9)); s.rect(k, base, 2, h - base, c * .55)
        nx, ny = max((w - 3) // step[0], 1), max((h - base - 4) // step[1], 1); on = r.random((ny, nx)); tint = r.integers(0, len(cols), (ny, nx)); rowtint = r.integers(0, len(cols), ny); full = r.random(ny) < .07; when = r.random((ny, nx))
        for j in range(ny):
            for i in range(nx):
                q = s.box(x + 2 + i * step[0], base + 3 + j * step[1], *win); a = on[j, i] < lit or full[j]
                if live and when[j, i] < .035: a ^= (when[j, i] * 28.6 < s.t) & (s.t < when[j, i] * 28.6 + .45)
                if a: s.C[q] = 0; s.L[q] = rgb(cols[rowtint[j] if full[j] else tint[j, i]]) * glow * (.55 + .9 * when[j, i])
                else: s.C[q] = c * .5
        if roof:
            s.rect(x - 1, h, w + 2, 1, c * 1.7)
            if w > 12:
                k = int(r.integers(2, w - 7)); s.rect(x + k, h, 5, 4, c * .8); s.rect(x + k, h + 4, 5, 1, c * 1.6)
                if r.random() < .6: a = x + int(r.integers(2, w - 2)); n = int(r.integers(6, 16)); s.rect(a, h, 1, n, c * .9); s.lamp(a, h + n, 1, 1, '#ff3355', 2.2 if (s.beat(4) + seed) % 2 else .3)
    def glyphs(s, x, y, n, col, seed, size=5, down=True, gap=2, k=1.8):
        """Signs in no language: strokes on a five by five grid."""
        r = s.rng(seed)
        for i in range(n):
            g = np.zeros((size, size), bool); g[int(r.integers(0, size)), :] = 1; g[:, int(r.integers(0, size))] = 1
            for _ in range(3):
                a, b = r.integers(0, size, 2); (g.__setitem__((slice(a, a + 3), b), 1) if r.random() < .5 else g.__setitem__((a, slice(b, b + 3)), 1))
            g[int(r.integers(1, size - 1)), int(r.integers(1, size - 1))] = 0
            for a in range(size):
                for b in range(size):
                    if g[a, b]: s.lamp(x + b + (0 if down else i * (size + gap)), y - a - (i * (size + gap) if down else 0), 1, 1, col, k)
    def sign(s, x, y, n, col, seed, down=True, frame=True, back='#0a0618', k=1.8, size=5, off=False):
        """A shop sign whose top left corner is x, y."""
        L = n * (size + 2) + 3; w, h = (size + 4, L) if down else (L, size + 4); s.rect(x, y - h, w, h, back); k = k * (.12 if off else 1)
        if frame: s.lamp(x, y - 1, w, 1, col, k * .7); s.lamp(x, y - h, w, 1, col, k * .7); s.lamp(x, y - h, 1, h, col, k * .7); s.lamp(x + w - 1, y - h, 1, h, col, k * .7)
        s.glyphs(x + 2, y - 3, n, col, seed, size, down, 2, k); return w, h
    def pipes(s, x, y0, y1, col, seed):
        c = rgb(col); s.rect(x, y0, 2, y1 - y0, c); s.rect(x, y0, 1, y1 - y0, c * 1.8)
        for y in range(y0 + 5, y1, 13): s.rect(x - 1, y, 4, 2, c * 1.3)
    def ac(s, x, y, col='#2a2850'): c = rgb(col); s.rect(x, y, 9, 6, c); s.rect(x, y + 5, 9, 1, c * 2); s.rect(x + 1, y + 1, 4, 3, c * .4); s.rect(x + 2 + s.beat(8) % 2, y + 1, 1, 3, c * 1.2); s.rect(x + 6, y + 1, 2, 1, c * .5); s.rect(x + 6, y + 3, 2, 1, c * .5)
    def bricks(s, m, k=.72, bw=7, bh=3): row = s.Y // bh; s.C[m & ((s.Y % bh == 0) | ((s.X + (row % 2) * (bw // 2 + 1)) % bw == 0))] *= k
    def steam(s, x, y, col='#8f7bd8', n=9, rise=34, k=.35, seed=1, wide=1.0):
        r = s.rng(seed)
        for i in range(n): f = (s.t * int(r.integers(1, 3)) + i / n) % 1; px = x + (np.sin(f * 5 + i) * 4 + f * 6 * (r.random() - .3)) * wide; s.haze(px, y + f * rise, 2.5 + f * 6 * wide, 2 + f * 4, col, k * f ** .4 * (1 - f) ** 1.3)
    # ---- weather and water
    def rain(s, n=90, seed=5, col='#a9b8ff', k=.13, length=7, slant=.25, floor=0):
        r = s.rng(seed); span = s.h + 30; m = np.zeros((s.h, s.w))
        for i in range(int(n * s.h / 128)):
            x0, f0, sp, near = r.random() * (s.w + 40), r.random(), int(r.integers(3, 6)), r.random(); y = s.h + 15 - ((s.t * sp + f0) % 1) * span; L = int(length * (.6 + near)); low = floor * r.random()
            for j in range(L):
                X, Y = int(x0 - (s.h - y - j) * slant), int(y + j)
                if 0 <= X < s.w and low <= Y < s.h: m[s.h - 1 - Y, X] = max(m[s.h - 1 - Y, X], k * (.5 + near))
        s.over = m[..., None] * rgb(col)
    def drops(s, y0, n=24, seed=8, col='#9fb0ff'):
        r = s.rng(seed)
        for i in range(n):
            f = (s.t * 4 + r.random()) % 1; x, y = int(r.random() * s.w), int(r.random() ** 1.3 * y0)
            if f < .5: w = 1 + int(f * 8); s.L[s.h - 1 - y, max(x - w, 0):x - w + 1] += rgb(col) * .35 * (1 - 2 * f); s.L[s.h - 1 - y, min(x + w, s.w - 1):x + w + 1] += rgb(col) * .35 * (1 - 2 * f)
    def mirror(s, y0, k=.55, wob=2.0, tint='#8a80ff', dark='#04030f', depth=1.0, breaks=0.0, seed=3):
        """What is above y0, seen again in the wet ground or the water below it."""
        r = s.rng(seed); base = s.h - y0
        for j in range(y0):
            src = base - 1 - int(j * depth); sh = int(round(np.sin(j * .9 + s.t * 2 * np.pi) * wob * (j / y0) + np.sin(j * 2.3 - s.t * 4 * np.pi) * wob * .5)); row = np.clip(np.arange(s.w) + sh, 0, s.w - 1); f = k * (1 - .55 * j / y0)
            if r.random() < breaks: f *= .35
            if src >= 0: g = .6 + .4 * rgb(tint); s.C[base + j] = s.C[src, row] * f * g + rgb(dark); s.L[base + j] = s.L[src, row] * f * g
    # ---- finish
    def light(s, amb=.55, near=1.5, far=2.6, bloom=.34, expo=1.0):
        a, b, c = blur(s.L, 2), blur(s.L, 7), blur(s.L, max(20, s.h // 6)); fall = a * near + b * near * 1.6 + c * far
        o = s.C * (amb + fall * 3.2) + s.L * 1.15 + a * bloom + b * bloom * .8 + c * bloom * .5 + s.air
        return (o + getattr(s, 'over', 0)) * expo

def tone(o): o = o * (1 + o * .10) / (1 + o * .40); return np.clip(o * 1.12, 0, 1) ** (1 / 2.2) * 255
def palette(frames, n):
    """The scene's own few colours: chosen from several moments of the loop, so none of them flickers."""
    im = Image.fromarray(np.concatenate(frames).astype('uint8')); p = im.quantize(n, method=Image.Quantize.MAXCOVERAGE, dither=Image.Dither.NONE); q = im.quantize(n, method=Image.Quantize.MEDIANCUT, kmeans=3, dither=Image.Dither.NONE); void = p
    return np.array(q.getpalette()[:n * 3]).reshape(-1, 3).astype(float)
def few(img, pal, dither=9.0):
    h, w, _ = img.shape; b = np.tile(BAYER, (h // 8 + 1, w // 8 + 1))[:h, :w, None] * dither; v = (img + b).reshape(-1, 3); W = np.array([.55, .8, .45]); d = ((v[:, None] - pal[None]) ** 2 * W).sum(-1); return pal[d.argmin(1)].reshape(h, w, 3).astype('uint8')
def play(fn, w, h, frames, only=None, colors=44):
    low = getattr(fn, 'low', 0); draw = lambda i: tone(fn(Scene(w, h + low, i / frames)))[:h]      # `low` rows of foreground are left out
    pal = palette([draw(i) for i in (0, frames // 3, frames * 2 // 3)], colors)
    return [Image.fromarray(few(draw(i), pal)) for i in (range(frames) if only is None else only)]
