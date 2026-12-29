"""The shapes of Nexus's mark, for mark.py and icons.py."""
# On a square of 1024: two stems (x, y, width, height), the slant between them, the dot (x, y, radius).
STEMS = [(270, 286, 132, 452), (622, 468, 132, 270)]; ROUND = 34; SLANT = [(296, 286), (402, 286), (728, 738), (622, 738)]; DOT = (688, 344, 82)
def stem(x, y, w, h, r, k=1, at=lambda v: v): return f'M{at(x + r):g} {at(y):g}h{(w - 2 * r) * k:g}a{r * k:g} {r * k:g} 0 0 1 {r * k:g} {r * k:g}v{(h - 2 * r) * k:g}a{r * k:g} {r * k:g} 0 0 1 {-r * k:g} {r * k:g}h{-(w - 2 * r) * k:g}a{r * k:g} {r * k:g} 0 0 1 {-r * k:g} {-r * k:g}v{-(h - 2 * r) * k:g}a{r * k:g} {r * k:g} 0 0 1 {r * k:g} {-r * k:g}z'
def shapes(k=1, off=0):
    """The three parts as path data, scaled by k around the middle and moved by off."""
    at = lambda v: (v - 512) * k + 512 * k + off; x, y, r = DOT
    return ''.join(stem(*s, ROUND, k, at) for s in STEMS), 'M' + 'L'.join(f'{at(a):g} {at(b):g}' for a, b in SLANT) + 'z', f'M{at(x - r):g} {at(y):g}a{r * k:g} {r * k:g} 0 1 0 {2 * r * k:g} 0a{r * k:g} {r * k:g} 0 1 0 {-2 * r * k:g} 0z'
