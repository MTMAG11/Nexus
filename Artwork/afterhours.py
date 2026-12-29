"""After Hours: one invented city, on one rainy night. Every scene is a corner of it, in the same light and the same few colours."""
from painter import *
INK, NIGHT, PLUM = '#0b0a24', '#15123c', '#2a1648'
def skyline(s, y=0, seed=1, far='#17124a', mid='#100c36', lit=.18, hs=(46, 88), glow='#7a2f9c'):
    r = s.rng(seed); s.haze(s.w * .5, y + 22, s.w * .6, 40, glow, .30); x = -4
    while x < s.w: w = int(r.integers(9, 20)); s.tower(x, w, y + int(r.integers(*hs)), far, seed * 31 + x, lit * .7, step=(3, 4), win=(1, 2), glow=.32, base=y, cols=('#6a5cff', '#b04ad8', '#4a8cff')); x += w + int(r.integers(-2, 3))
    s.haze(s.w * .5, y + 10, s.w * .7, 22, glow, .16); x = -9
    while x < s.w: w = int(r.integers(14, 28)); s.tower(x, w, y + int(r.integers(int(hs[0] * .6), int(hs[1] * .72))), mid, seed * 57 + x, lit, step=(4, 5), glow=.42, base=y); x += w + int(r.integers(-1, 7))
CAT = ['k...k..', 'kkkkk..', 'kkkkk..', '.kkkkk.', '.kkkkkk', '.kkkkkk', '.kkkkkk']
UMB = ['.....r.....', '...rrrrr...', '..rrrrrrr..', '.rrrrrrrrr.', 'rrrrrrrrrrr', 'r..r.h.r..r', '.....h.....', '....kkk....', '....kkk....', '...kkkkk...', '..kkkkkkk..', '..kkkkkkk..', '..kkkkkkk..', '..kkkkkk...', '..kkkkkk...', '...kkkkk...', '...kkkkk...', '...kk.kk...', '...kk.kk...', '...kk.kk...', '...kk.kk...', '...bb.bb...']

def noodle_bar(s):
    s.sky(['#1c0f40', '#120b34', '#070620', '#04041a']); skyline(s, 30, 3, hs=(50, 100)); G = 26
    s.rect(0, G, 74, 200, '#1a1338'); m = s.box(0, G, 74, 200); s.bricks(m)                               # the building on the left
    s.pipes(66, G, 200, '#241a4a', 1); s.ac(48, 92); s.ac(14, 104); s.rect(8, 78, 16, 20, '#0a0820'); s.lamp(9, 79, 6, 18, '#5a4aff', .35); s.lamp(17, 79, 6, 18, '#5a4aff', .35); s.rect(9, 88, 14, 1, '#0a0820'); s.rect(6, 76, 20, 2, '#33265e')
    s.tower(236, 90, 230, '#171038', 12, .16, base=G); s.pipes(232, G, 230, '#241a4a', 4)
    s.sign(222, 118, 5, '#3fe0ff', 21, off=s.beat(40) in (11, 13)); s.sign(80, 110, 4, '#ff3f9e', 8); s.line(66, 100, 80, 106, '#332a60'); s.line(236, 112, 222, 112, '#332a60')
    s.line(74, 96, 236, 104, '#0a0820', 9); s.line(74, 90, 236, 98, '#0a0820', 14)
    # the stall
    s.rect(84, G, 130, 46, '#2a1438'); s.rect(90, G + 16, 118, 27, '#46202c'); s.lamp(92, G + 40, 114, 2, '#ffb060', 1.5)
    for i, x in enumerate(range(94, 204, 11)): s.rect(x, G + 28, 8, 9, '#6a3420'); s.rect(x + 1, G + 28, 3, 6, ['#d8703a', '#5a9a8a', '#c8a050', '#b0406a'][i % 4]); s.rect(x + 5, G + 28, 2, 5, ['#6ab0a0', '#d8a050', '#a85080', '#d07040'][i % 4])
    s.rect(92, G + 26, 114, 1, '#a8602e'); s.art(136, G + 14, ['...kkk...', '..wwwww..', '..wwwww..', '...fff...', '...fff...', '..wwwww..', '.wwwwwww.', '.wwwwwww.', '.wwwwwww.', '.ww.www.w', 'www.wwwww', 'w.w.www..'], dict(k='#2a1838', w='#d8c8d8', f='#d89070'))
    s.rect(84, G + 10, 130, 6, '#7a3a2a'); s.rect(84, G + 15, 130, 1, '#ffb070'); s.rect(84, G, 130, 10, '#331a3c'); s.C[s.box(84, G, 130, 10) & (s.X % 8 == 0)] *= .5
    for x in (112, 166, 192): s.rect(x, G + 16, 7, 1, '#e8d8d0'); s.rect(x + 1, G + 15, 5, 1, '#8a5a6a'); s.steam(x + 3, G + 18, '#c890a0', 5, 18, .22, x, .5)
    for i in range(10): s.rect(86 + i * 13, G + 38, 12, 8, '#a01f4a' if i % 2 else '#5a1238'); s.rect(86 + i * 13, G + 37 - (i + s.beat(4)) % 2, 12, 2, '#d8406a' if i % 2 else '#8a1f4a')
    s.rect(80, G + 46, 138, 4, '#3a1c4a'); s.rect(80, G + 49, 138, 1, '#8a4a7a'); s.sign(118, G + 62, 8, '#ffd070', 5, down=False, k=1.7)
    for i, x in enumerate((92, 104, 188, 200)):
        y = G + 24 + int(round(np.sin(2 * np.pi * (s.t + i * .2)))); s.line(x + 3, y + 8, x + 3, G + 38, '#0a0820'); s.lamp(x, y + 1, 7, 6, '#ff4a3a', 1.25); s.lamp(x + 1, y, 5, 8, '#ff7a4a', 1.4); s.rect(x + 2, y + 8, 3, 1, '#2a1020'); s.rect(x + 2, y - 1, 3, 1, '#2a1020'); s.C[s.box(x, y + 3, 7, 1)] = 0
    for x in (108, 128, 178): s.rect(x + 2, G - 4, 2, 11, '#4a3a6a'); s.rect(x, G + 6, 6, 2, '#8a3a5a'); s.rect(x + 1, G - 5, 4, 1, '#4a3a6a')
    s.art(124, G - 6 + 2, ['..kkkk....', '.kkkkkk...', '.kkkkkk...', '..kkkk....', '.jjjjjj...', 'jjjjjjjj..', 'jjjjjjjjj.', 'jjjjjjj.jj', 'jjjjjjj...', 'jjjjjjj...', '.jjjjjj...', '.pppppp...', '.ppppppp..', '..pp.ppp..', '.....pp...', '.....pp...'], dict(k='#1a1030', j='#2f4a8a', p='#16102e'), rim='#6a7ad8')
    s.mirror(G, .62, 1.6, '#9a90ff'); s.art(250, 10, UMB, dict(r='#ff4a90', h='#a8a0c8', k='#2c2468', b='#0a0820'), rim='#c05ac8'); s.steam(30, G, '#6a5ac0', 7, 30, .16, 4)
    s.drops(G); s.rain(100); return s.light()

def rooftop(s):
    s.sky(['#54206a', '#2c1558', '#120c3a', '#070622']); r = s.rng(4); mx, my = s.w * .70, 92
    s.haze(mx, my, 60, 46, '#b04ad8', .35); d = np.hypot(s.X - mx, s.Y - my); m = d < 21; s.C[m] = 0; s.L[m] = rgb('#ffd9f0') * .62; crater = m & (np.hypot(s.X - mx + 7, s.Y - my - 5) < 5) | m & (np.hypot(s.X - mx - 6, s.Y - my + 7) < 4) | m & (np.hypot(s.X - mx - 8, s.Y - my - 8) < 2.5); s.L[crater] *= .62
    for i in range(3): y = int(my - 14 + i * 12); x0 = int(mx - 34 + i * 9 + 3 * np.sin(2 * np.pi * (s.t + i / 3))); s.haze(x0 + 30, y, 26, 2.2, '#5a2a86', .30)
    skyline(s, 18, 9, hs=(40, 74), lit=.26); s.sign(206, 84, 5, '#ff3f9e', 31); s.sign(262, 70, 4, '#3fe0ff', 17); s.sign(150, 58, 7, '#ffb054', 12, down=False)
    G = 22; s.rect(0, 0, s.w, G, '#16112f'); s.rect(0, G, s.w, 3, '#2c2256'); s.rect(0, G + 3, s.w, 1, '#6a4aa8'); m = s.box(0, 0, s.w, G); s.bricks(m, .7, 11, 5)
    # water tower
    for x in (24, 38, 52): s.rect(x, G + 4, 2, 26, '#1a1436')
    s.line(24, G + 6, 54, G + 28, '#1a1436'); s.line(54, G + 6, 24, G + 28, '#1a1436'); s.rect(18, G + 30, 42, 30, '#241a46'); s.C[s.box(18, G + 30, 42, 30) & (s.X % 5 == 0)] *= .6; s.rect(18, G + 40, 42, 1, '#3a2c68'); s.rect(18, G + 52, 42, 1, '#3a2c68'); s.rect(58, G + 30, 2, 30, '#5a3a90')
    for j in range(10): s.rect(16 + j * 2 + j // 2, G + 60 + j, 46 - j * 5, 1, '#2f2258')
    s.ac(92, G + 4); s.ac(104, G + 4); s.steam(100, G + 10, '#8a6ad0', 7, 26, .2, 3); s.line(66, G + 48, 320, G + 60, '#0a0820', 10)
    for i in range(9): x = 78 + i * 27; y = int(G + 48 + (x - 66) * .047 - 40 * ((x - 66) / 254) * (1 - (x - 66) / 254)); s.lamp(x, y - 3, 2, 2, ['#ffc060', '#ff5fa0', '#60e0ff'][i % 3], 1.7 if (s.beat(8) + i) % 4 else .7)
    sway = s.beat(4) % 2; s.art(130, G + 3, ['....kkkk....', '...kkkkkk...', '..hkkkkkk...', '..hkkkkkk...', '..h.kkkk....', '...jjjjjj...', '..jjjjjjjj..', '.jjjjjjjjj..', '.jjjjjjjjjj.', '.jjjjjjjjjj.', '..jjjjjjjjj.', '..pppppppppp', '..ppppppppppp'], dict(k='#20163f', j='#7a3fa8', p='#2c2460', h='#ff70b8'), 'h', rim='#e88ad8')
    s.art(148, G + 4, (['..k...'] if sway else ['.k....']) + CAT, dict(k='#1a1338'), rim='#b86ac8'); s.rect(140, G, 3, 1, '#15102e'); return s.light(near=1.4)

def last_train(s):
    s.sky(['#321a5e', '#1a1048', '#0a0828', '#05041a']); skyline(s, 24, 14, hs=(54, 100), lit=.22); G = 20; s.tower(-6, 48, 112, '#19123e', 5, .2, base=G); s.sign(44, 104, 5, '#ff4aa0', 41); s.sign(276, 112, 6, '#45d8ff', 44); s.tower(286, 60, 200, '#19123e', 8, .22, base=G)
    y = 52; s.rect(0, y - 8, s.w, 8, '#1f174a'); s.rect(0, y - 1, s.w, 1, '#6a50b0'); s.rect(0, y - 8, s.w, 1, '#0c0922'); s.C[s.box(0, y - 7, s.w, 6) & ((s.X + s.Y) % 12 < 2)] *= .55
    for x in range(20, s.w, 74): s.rect(x, G, 9, y - 8 - G, '#1a1440'); s.rect(x, G, 2, y - 8 - G, '#3a2c78'); s.rect(x - 4, y - 12, 17, 4, '#241a52'); s.lamp(x + 3, y - 15, 3, 2, '#ffb868', 1.5)
    x0 = int(-250 + ((s.t + .62) % 1) * (s.w + 270)); s.line(0, y + 30, s.w, y + 30, '#120e30')
    for c in range(4):
        x = x0 + c * 61
        if x > s.w or x < -62: continue
        s.rect(x, y + 1, 59, 20, '#3b3f78'); s.rect(x, y + 20, 59, 1, '#a8a0e8'); s.rect(x, y + 5, 59, 2, '#e0407a'); s.rect(x + 1, y, 57, 1, '#0a0820'); s.rect(x + 59, y + 4, 2, 13, '#0f0c2a')
        for w in range(6): s.lamp(x + 4 + w * 9, y + 10, 6, 7, '#ffe0a0', .95)
        for w in range(6):
            if (w * 7 + c * 5) % 4 == 0: s.rect(x + 5 + w * 9, y + 10, 4, 4, '#2a1a3a'); s.rect(x + 6 + w * 9, y + 14, 2, 2, '#2a1a3a')
        for w in (18, 45): s.rect(x + w, y + 2, 1, 17, '#22244e')
        if c == 3: s.rect(x + 56, y + 1, 5, 17, '#4a4f90'); s.lamp(x + 58, y + 11, 3, 6, '#b8e8ff', 1.0); s.lamp(x + 60, y + 5, 2, 2, '#fff2d0', 3.2); s.haze(x + 76, y + 6, 22, 5, '#ffe8c0', .30)
    if s.beat(40) % 9 == 3 and -20 < x0 + 120 < s.w: s.lamp(min(max(x0 + 120, 0), s.w - 3), y + 23, 2, 6, '#b8d8ff', 3)
    s.rect(100, G, 62, 18, '#170f36'); s.lamp(104, G + 3, 24, 11, '#ff9a4a', .5); s.lamp(132, G + 3, 24, 11, '#ff9a4a', .42); s.rect(98, G + 17, 66, 3, '#4a1f5a'); s.rect(115, G + 3, 1, 11, '#170f36'); s.rect(143, G + 3, 1, 11, '#170f36'); s.sign(108, G + 28, 6, '#ff70c0', 19, down=False)
    s.mirror(G, .7, 1.8); s.art(188, 12, UMB, dict(r='#45d8f8', h='#a8a0c8', k='#322a6c', b='#0a0820'), rim='#5a9ad8'); s.drops(G); s.rain(90, 9); return s.light()

def arcade_row(s):
    s.C[:] = rgb('#120a2a'); G = 30; m = s.box(0, G, s.w, s.h); s.C[m & ((s.X % 40) == 0)] *= .4
    for i, c in enumerate(('#ff2f9a', '#38d8ff')): s.lamp(0, 112 - i * 5, s.w, 1, c, 1.1)
    s.sign(118, 110 if s.h < 150 else 112, 11, '#ffcf5a', 61, down=False, k=1.5)
    cols = ['#ff4a9a', '#4ad8ff', '#a86aff', '#ffb04a', '#4affb8', '#ff5a5a', '#6a8aff']
    for i in range(8):
        x = 6 + i * 39; c = cols[i % 7]; body = '#231650' if i % 2 else '#2b1548'
        s.rect(x, G, 31, 66, body); s.rect(x, G, 2, 66, '#4a329a'); s.rect(x + 29, G, 2, 66, '#120a28'); s.rect(x + 1, G + 58, 29, 9, '#0c0820'); s.lamp(x + 2, G + 59, 27, 7, c, .55); s.glyphs(x + 5, G + 65, 3, '#fff4ff', 70 + i, 5, False, 3, 1.3)
        s.rect(x + 3, G + 30, 25, 25, '#07051a'); X, Y = x + 5, G + 33; r = s.rng(90 + i); s.lamp(X, Y, 21, 20, c, .10); k = i % 4; b = s.beat(20)
        if k == 0:                                                           # a ship under falling things
            for j in range(9): s.lamp(X + int(r.integers(0, 20)), Y + (int(r.integers(0, 20)) - b * int(r.integers(1, 3))) % 20, 1, 1, '#ffffff', 1.3)
            q = X + 9 + int(round(6 * np.sin(2 * np.pi * s.t))); s.lamp(q - 1, Y + 1, 4, 1, c, 2); s.lamp(q, Y + 2, 2, 2, c, 2); s.lamp(q, Y + 5 + b * 3 % 14, 1, 2, '#ffe070', 2.2)
        elif k == 1:                                                         # blocks
            hs = r.integers(1, 9, 7)
            for j in range(7): s.lamp(X + j * 3, Y, 2, int(hs[j]), cols[(j + i) % 7], 1.0)
            s.lamp(X + 9, Y + 18 - (b % 10), 5, 2, cols[b // 10 % 7], 1.8)
        elif k == 2:                                                         # hills going by
            for j in range(21): z = int(4 + 3 * np.sin((j + b * 1.05) * .6)); s.lamp(X + j, Y, 1, z, '#4affb8', .8)
            s.lamp(X + 6, Y + 9 + (2 if b % 5 < 2 else 0), 3, 3, '#ffe070', 2); s.lamp(X + 15, Y + 14, 4, 4, '#ff70c0', .9)
        else:                                                                # a maze and its walker
            for j in range(5): s.lamp(X, Y + j * 5, 21, 1, c, .8)
            q = b % 20; s.lamp(X + q, Y + 6, 3, 3, '#ffe070', 2); [s.lamp(X + j, Y + 7, 1, 1, '#ffffff', 1.2) for j in range(q + 4, 21, 3)]; s.lamp(X + (q - 7) % 20, Y + 11, 3, 3, '#ff5a7a', 1.8)
        s.rect(x - 1, G + 24, 33, 5, '#3a2a78'); s.rect(x - 1, G + 28, 33, 1, '#8a70d8'); s.rect(x + 6, G + 29, 1, 3, '#c0b8e0'); s.lamp(x + 5, G + 31, 3, 2, '#ff4a5a', 1.2)
        for j in range(3): s.lamp(x + 15 + j * 5, G + 27, 2, 1, cols[(i + j) % 7], 1.6 if (b + j + i) % 5 else .4)
        s.rect(x + 10, G + 6, 11, 11, '#160e34'); s.lamp(x + 13, G + 11, 1, 3, '#ffb04a', 1.2); s.lamp(x + 17, G + 11, 1, 3, '#ffb04a', 1.2)
    for x, j, h in ((52, '#3f2a7a', 0), (210, '#7a2a5a', 1)):
        s.art(x, G - 7, ['....kkkkk...', '...kkkkkkk..', '...kkkkkkk..', '...kkkkkkk..', '....kkkkk...', '..jjjjjjjj..', '.jjjjjjjjjj.', 'jjjjjjjjjjjj', 'jjjjjjjjjjjj', 'jjjjjjjjjjjj', 'jj.jjjjjj.jj', 'jj.jjjjjj.jj', '...jjjjjj...', '...pppppp...', '...pppppp...', '...ppp.pp...', '...pp..pp...', '...pp..pp...', '...pp..pp...', '...pp..pp...', '...pp..pp...', '...bbb.bbb..'], dict(k='#1c1236', j=j, p='#1c1540', b='#d8d0f0'), rim='#a070d8')
    s.C[s.box(0, G - 1, s.w, 1)] = rgb('#0a0618'); keep = s.C.copy(), s.L.copy(); s.mirror(G - 8, .42, 1.0, '#b090ff', '#0a0420', breaks=.0); s.rect(0, G - 9, s.w, 1, '#3a1f68'); void = keep; return s.light(.5, 1.5, 2.2)

def night_shift(s):
    s.C[:] = rgb('#170f30'); wx, wy, ww, wh = 70, 44, 184, s.h - 54
    o = Scene(s.w, s.h, s.t); o.sky(['#4a1f6e', '#231252', '#0c0a30', '#06051c']); skyline(o, 40, 23, hs=(28, 62), lit=.3); o.sign(118, 92, 4, '#ff4aa8', 71); o.sign(204, 98, 5, '#48dcff', 72); o.rain(120, 12); m = s.box(wx, wy, ww, wh); s.C[m], s.L[m], s.air[m] = o.C[m], o.L[m], o.air[m]; s.over = np.where(m[..., None], o.over, 0)
    r = s.rng(6)
    for i in range(26): x, y = wx + int(r.random() * ww), wy + wh - (int(r.random() * wh + s.t * wh * (i % 3 == 0)) % wh) - 1; s.C[s.h - 1 - y, min(x, s.w - 1)] += rgb('#8a80d8') * .5
    for x in (wx - 3, wx + ww // 2 - 1, wx + ww): s.rect(x, wy - 3, 3, wh + 6, '#2f2260')
    for y in (wy - 3, wy + wh): s.rect(wx - 3, y, ww + 6, 3, '#2f2260')
    s.rect(wx - 6, wy - 5, ww + 12, 2, '#46338a')
    # shelf, books, plant, string lights
    s.rect(8, 84, 48, 2, '#4a3488'); x = 10
    for i in range(9): w, h = 3 + i % 3, 12 + (i * 5) % 7; s.rect(x, 86, w, h, ['#c0406a', '#3a7aa8', '#d89048', '#6a4ab8', '#3a9a88'][i % 5]); s.rect(x, 86 + h - 4, w, 1, '#e8d8e8'); x += w + 1
    s.rect(268, 82, 44, 2, '#4a3488'); s.rect(274, 84, 9, 8, '#b85a4a'); [s.line(278, 91, 278 + int(12 * np.sin(a)), 91 + int(13 * np.cos(a)), '#3aa878') for a in np.linspace(-1.5, 1.5, 9)]; [s.line(279, 91, 279 + int(15 * np.sin(a)), 86 + int(9 * np.cos(a)), '#2a7a68') for a in (-1.9, 1.8, 2.1)]
    s.rect(292, 84, 14, 11, '#20184a'); s.lamp(294, 86, 10, 7, '#ffb060', .9); s.line(0, 116, 320, 118, '#0c0820', 6)
    for i in range(16): u = i / 15; s.lamp(int(4 + u * 310), int(116 + 2 * u - 24 * u * (1 - u)) - 3, 2, 2, ['#ffb060', '#ff70b0', '#70d8ff', '#b090ff'][i % 4], 1.5 if (s.beat(10) + i) % 5 else .6)
    # the desk
    s.rect(0, 0, s.w, 26, '#2a1838'); s.rect(0, 25, s.w, 3, '#6a3a5a'); s.rect(0, 28, s.w, 1, '#c07a80'); s.C[s.box(0, 0, s.w, 25) & (s.Y % 8 == 0)] *= .6
    for x, w, h, c in ((104, 62, 38, '#4ad8ff'), (170, 48, 34, '#ff60b8')):
        s.rect(x + w // 2 - 4, 28, 8, 6, '#1a1438'); s.rect(x + w // 2 - 10, 28, 20, 2, '#2f2660'); s.rect(x, 33, w, h, '#0d0a24'); s.rect(x, 33 + h - 1, w, 1, '#5a4a9a'); s.rect(x + 2, 35, w - 4, h - 4, '#0b1030'); s.L[s.box(x + 2, 35, w - 4, h - 4)] = rgb(c) * .035; q = s.rng(x)
        if w > 50:
            for j in range(9): n = int(q.integers(8, 44)); ind = int(q.integers(0, 4)) * 3; n = min(n, w - 10 - ind); n = n if j else int(n * ((s.beat(20) % 20) / 19)); s.lamp(x + 5 + ind, 35 + 3 * (9 - j) - 1, n, 1, ['#7ae8ff', '#ff8ad0', '#ffd080', '#b0a0ff'][int(q.integers(0, 4))], 1.3)
        else:
            for j in range(20): z = int(3 + 9 * abs(np.sin(j * .7 + 2 * np.pi * s.t * (1 + j % 2))) * (.5 + .5 * q.random())); s.lamp(x + 4 + j * 2, 40, 1, z, '#ff90d0' if j % 2 else '#ffd080', 1.4)
            s.lamp(x + 8, 58, 26, 1, '#ffe0f0', 1)
    s.rect(112, 26, 44, 3, '#3a2c70'); [s.lamp(113 + j * 3, 28, 2, 1, ['#ff60a0', '#60d8ff', '#a080ff'][(j + s.beat(10)) % 3], .8) for j in range(14)]
    s.rect(232, 28, 9, 9, '#d8608a'); s.rect(241, 31, 3, 4, '#d8608a'); s.rect(233, 36, 7, 1, '#3a1a2a'); s.steam(236, 38, '#d0a0c8', 6, 20, .24, 9, .5)
    s.rect(20, 28, 12, 2, '#3a2a58'); s.rect(25, 30, 2, 26, '#7a5a90'); [s.rect(16 + j, 56 + j, 20 - 2 * j, 1, '#b86a48') for j in range(8)]; s.lamp(18, 54, 16, 2, '#ffc070', 2.4); s.haze(26, 44, 16, 14, '#ff9a50', .22)
    s.art(64, 28, ['..k...k......', '..kkkkk......', '.kkkkkkk.....', '.kykkykk.....' if s.beat(20) % 11 else '.kkkkkkk.....', '.kkkkkkk.....', '..kkkkkkkk...', '..kkkkkkkkk..', '..kkkkkkkkkk.', '..kkkkkkkkkk.', '.kkkkkkkkkkkk'], dict(k='#2c2050', y='#ffe070'), 'y'); s.rect(48, 28, 13, 3, '#3a7aa8'); s.rect(47, 31, 14, 3, '#c0406a'); return s.light(.5, 1.5, 2.4)
rooftop.low, night_shift.low, arcade_row.low = 12, 15, 8
SCENES = [noodle_bar, rooftop, last_train, arcade_row, night_shift]
