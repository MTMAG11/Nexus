#!/usr/bin/env python3
"""Draws the Nexus pixel-art loops: original scenes, written as real GIF files plus one still PNG each.

Run from NexusExtension:  python3 -B scripts/pixel-art.py          (needs Pillow)
Writes src/media/pixel/<id>.gif and <id>.png. Every scene is drawn here from shapes; nothing is traced or copied.
Each motion is periodic over FRAMES, so the loops have no seam.
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

W, H, FRAMES, MS = 160, 64, 24, 120
TAU = math.pi * 2
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'src', 'media', 'pixel')


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def mix(a, b, t):
    a, b = rgb(a) if isinstance(a, str) else a, rgb(b) if isinstance(b, str) else b
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


class Canvas:
    def __init__(self):
        self.im = Image.new('RGB', (W, H))
        self.d = ImageDraw.Draw(self.im)

    def px(self, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < W and 0 <= y < H:
            self.im.putpixel((x, y), rgb(c) if isinstance(c, str) else c)

    def rect(self, x, y, w, h, c):
        if w > 0 and h > 0:
            self.d.rectangle([int(x), int(y), int(x) + int(w) - 1, int(y) + int(h) - 1], fill=c)

    def line(self, pts, c, width=1):
        self.d.line([(int(a), int(b)) for a, b in pts], fill=c, width=width)

    def poly(self, pts, c):
        self.d.polygon([(int(a), int(b)) for a, b in pts], fill=c)

    def disc(self, x, y, r, c):
        self.d.ellipse([int(x - r), int(y - r), int(x + r), int(y + r)], fill=c)

    def sky(self, *stops, top=0, bottom=H):
        """A dithered vertical gradient through the given colours."""
        n = len(stops) - 1
        for y in range(top, bottom):
            f = (y - top) / max(1, bottom - top - 1) * n
            i = min(int(f), n - 1)
            frac = f - i
            for x in range(W):
                self.px(x, y, stops[i + 1] if frac * 16 > BAYER[y % 4][x % 4] + .5 else stops[i])

    def ridge(self, base, amp, seed, c, period=W, offset=0):
        r = random.Random(seed)
        waves = [(r.randint(1, 3), r.random() * TAU, r.uniform(.3, 1)) for _ in range(3)]
        for x in range(W):
            u = (x + offset) / period * TAU
            h = sum(a * math.sin(k * u + p) for k, p, a in waves) / 2
            y = int(base - h * amp)
            self.rect(x, y, 1, H - y, c)

    def pine(self, x, y, h, c):
        for i in range(h):
            half = max(0, int((i % 4 + i * .6) * .55))
            self.rect(x - half, y - h + i, half * 2 + 1, 1, c)

    def stars(self, t, seed, n=45, c='#ffffff', low=40, dim='#5a6390'):
        r = random.Random(seed)
        for _ in range(n):
            x, y, p = r.randrange(W), r.randrange(low), r.random()
            v = math.sin((t + p) * TAU)
            self.px(x, y, c if v > .35 else dim)


def wrap(v, size):
    return v % size


# ---------------------------------------------------------------- city
def rain(cv, t, seed, n, c, length=3, slant=1):
    r = random.Random(seed)
    for _ in range(n):
        x, y, s = r.randrange(W), r.randrange(H), r.choice((2, 3))
        yy = wrap(y + t * H * s, H)
        cv.line([(x - slant * yy / 8 % W, yy), (x - slant * yy / 8 % W - slant, yy + length)], c)


def windows(cv, t, x, y, w, h, seed, on='#ffd27a', off='#232a4a', gap=4):
    r = random.Random(seed)
    for yy in range(y + 2, y + h - 2, gap):
        for xx in range(x + 2, x + w - 2, gap):
            p = r.random()
            lit = p < .28 or (p > .93 and math.sin((t + p * 7) * TAU) > 0)
            cv.rect(xx, yy, 2, 2, on if lit else off)


def skyline(cv, t, seed, base, hmin, hmax, c, lit=True, on='#ffd27a'):
    r = random.Random(seed)
    x = -2
    while x < W:
        w, h = r.randrange(11, 22), r.randrange(hmin, hmax)
        cv.rect(x, base - h, w, H, c)
        if lit:
            windows(cv, t, x, base - h, w, h, seed + x, on=on, off=mix(c, '#ffffff', .07))
        x += w + r.randrange(0, 3)


def rainy_street(cv, t):
    cv.sky('#141433', '#2b2457', '#4a2f66')
    skyline(cv, t, 3, 46, 18, 38, rgb('#1b1b3c'))
    skyline(cv, t, 9, 50, 6, 20, rgb('#101028'), on='#8fd8ff')
    cv.rect(0, 50, W, 14, '#141232')
    for x, c in ((22, '#ff4fa3'), (74, '#4fe3ff'), (126, '#ffd14f')):
        flick = math.sin((t * 3 + x) * TAU) > -.8
        cv.rect(x, 33, 14, 5, c if flick else mix(c, '#101028', .6))
        for y in range(52, 64, 2):
            dx = int(2 * math.sin((t * 2 + y * .13 + x) * TAU))
            cv.rect(x + 2 + dx, y, 10 - (y - 52) // 3, 1, mix(c, '#141232', (y - 48) / 20))
    rain(cv, t, 5, 70, '#7d8ac0')


def rooftops(cv, t):
    cv.sky('#0b1030', '#1d2a5c', '#3b4a80')
    cv.stars(t, 11, 40, low=28)
    cv.disc(128, 13, 7, '#f4ecc8')
    skyline(cv, t, 21, 52, 12, 30, rgb('#18214a'))
    skyline(cv, t, 4, 66, 8, 22, rgb('#0b0f2a'))
    for x in (30, 92, 140):
        cv.line([(x, 44), (x, 34)], '#0b0f2a')
        cv.px(x, 33, '#ff5a5a' if (t * 2 + x / 7) % 1 < .5 else '#40202a')
    cx = wrap(t * (W + 40) - 20, W + 40) - 20
    cv.rect(cx, 9, 3, 1, '#c8d0ff')
    cv.px(cx + 3, 9, '#ff6060' if (t * 8) % 1 < .5 else '#60ff90')


def sunset_bridge(cv, t):
    cv.sky('#43275a', '#a8486a', '#f08a5d', '#f9c36b', bottom=40)
    cv.disc(80, 34, 11, '#ffe39a')
    skyline(cv, t, 8, 40, 4, 16, rgb('#5a2f55'), lit=False)
    cv.sky('#7a3a5c', '#3a2150', top=40)
    for y in range(42, 62, 3):
        w = 22 - (y - 40) // 2 + int(3 * math.sin((t + y * .1) * TAU))
        cv.rect(80 - w // 2, y, w, 1, '#f7b267')
    deck = '#1f1233'
    cv.rect(0, 36, W, 2, deck)
    for tower in (36, 124):
        cv.rect(tower - 1, 14, 3, 30, deck)
    for a, b in ((-16, 36), (36, 124), (124, 176)):
        pts = [(a + (b - a) * i / 20, 15 + 19 * (1 - (2 * i / 20 - 1) ** 2)) for i in range(21)]
        cv.line(pts, deck)
    for i in range(6):
        x = wrap(i * 29 + t * 29, W + 10) - 5
        cv.rect(x, 35, 2, 1, '#fff2b0')
        cv.rect(W - x - 8, 37, 2, 1, '#ff6b6b')


def snow(cv, t, seed, n, c='#ffffff', drift=3):
    r = random.Random(seed)
    for _ in range(n):
        x, y, p = r.randrange(W), r.randrange(H), r.random()
        yy = wrap(y + t * H, H)
        cv.px(wrap(x + drift * math.sin((t + p) * TAU), W), yy, c)


def snowy_town(cv, t):
    cv.sky('#1b2350', '#40507f', '#7b84a8')
    cv.ridge(40, 8, 4, '#56628f')
    cv.rect(0, 52, W, 12, '#dfe6f5')
    r = random.Random(2)
    x = 4
    while x < W - 14:
        w, h = r.randrange(16, 26), r.randrange(12, 20)
        body = r.choice(('#7a3f4f', '#2f5266', '#5d4a7a', '#3f5f4a'))
        cv.rect(x, 52 - h, w, h, body)
        cv.poly([(x - 2, 52 - h), (x + w // 2, 52 - h - 9), (x + w + 1, 52 - h)], '#e8eefc')
        for wx in range(x + 3, x + w - 4, 7):
            cv.rect(wx, 52 - h + 4, 4, 4, '#ffcf6e' if r.random() < .7 else '#1f2440')
        cv.rect(x + w - 5, 52 - h - 9, 3, 5, body)
        for k in range(3):
            f = (t + k / 3 + x / 50) % 1
            cv.disc(x + w - 4 + 4 * f, 52 - h - 11 - 10 * f, 1 + f, mix('#c9d0e6', '#40507f', f))
        x += w + r.randrange(5, 10)
    snow(cv, t, 7, 70)


def night_train(cv, t):
    cv.sky('#12153a', '#2a2f66', '#6a4a7a')
    cv.stars(t, 4, 35, low=26)
    skyline(cv, t, 31, 44, 8, 26, rgb('#171b40'))
    cv.rect(0, 50, W, 14, '#0c0e26')
    cv.rect(0, 47, W, 3, '#2b2f55')
    for x in range(0, W, 20):
        cv.rect(x, 50, 2, 14, '#20244a')
    head = wrap(t * (W + 130) + 132, W + 130) - 110
    for i in range(3):
        x = head + i * 36
        cv.rect(x, 36, 34, 11, '#c9d2ea')
        cv.rect(x, 44, 34, 1, '#d1495b')
        for wx in range(int(x) + 3, int(x) + 31, 6):
            cv.rect(wx, 38, 4, 4, '#ffe08a')


# ---------------------------------------------------------------- rooms
def window_frame(cv, x, y, w, h, c):
    cv.rect(x - 2, y - 2, w + 4, 2, c)
    cv.rect(x - 2, y + h, w + 4, 3, c)
    cv.rect(x - 2, y, 2, h, c)
    cv.rect(x + w, y, 2, h, c)
    cv.rect(x + w // 2, y, 1, h, c)
    cv.rect(x, y + h // 2, w, 1, c)


def study_desk(cv, t):
    cv.rect(0, 0, W, H, '#2c2140')
    cv.rect(12, 8, 56, 34, '#17214a')
    r = random.Random(1)
    for _ in range(34):
        x, y = r.randrange(12, 68), r.randrange(8, 42)
        yy = 8 + wrap(y - 8 + t * 34 * 2, 34)
        cv.rect(x, yy, 1, 3, '#6c7fc4')
    window_frame(cv, 12, 8, 56, 34, '#5b4a6e')
    cv.rect(0, 46, W, 18, '#6b4434')
    cv.rect(0, 46, W, 2, '#8c5c45')
    glow = 1 + math.sin(t * TAU * 2) * .04
    cv.poly([(112 - 26 * glow, 46), (108, 24), (122, 24), (118 + 26 * glow, 46)], '#54385a')
    cv.poly([(104, 24), (110, 16), (120, 16), (126, 24)], '#e8a33d')
    cv.rect(114, 24, 2, 22, '#d9a066')
    cv.rect(108, 45, 14, 2, '#d9a066')
    for i, c in enumerate(('#b8483f', '#3f7f8c', '#d7b04a')):
        cv.rect(82, 42 - i * 4, 18 - i * 2, 4, c)
    cv.rect(136, 39, 8, 8, '#d8dee9')
    cv.rect(144, 41, 2, 4, '#d8dee9')
    for k in range(2):
        f = (t * 1.0 + k * .5) % 1
        cv.px(139 + 2 * math.sin((f + k) * TAU), 37 - f * 10, mix('#d8dee9', '#2c2140', f))
    cv.rect(40, 43, 26, 3, '#e8e4d8')
    px = 42 + int((t * 3 % 1) * 20)
    cv.line([(px, 42), (px + 5, 35)], '#f4d35e')


def flame(cv, t, cx, base, spread, height, seed):
    r = random.Random(seed)
    for layer, c in ((1.0, '#c9362c'), (.72, '#f2802e'), (.44, '#ffd257')):
        for i in range(-spread, spread + 1, 2):
            p = r.random()
            h = height * layer * (1 - (abs(i) / (spread + 1)) ** 2) * (.75 + .25 * math.sin((t * 3 + p) * TAU))
            sway = math.sin((t * 2 + p) * TAU) * 1.5 * layer
            cv.poly([(cx + i * layer - 2, base), (cx + i * layer + sway, base - h), (cx + i * layer + 2, base)], c)
    for k in range(9):
        f = (t + k / 9) % 1
        cv.px(cx + math.sin((f * 2 + k) * TAU) * spread * .8, base - height * .5 - f * height * 1.2, mix('#ffd257', '#2a1a1c', f))


def fireplace(cv, t):
    cv.rect(0, 0, W, H, '#3a2226')
    for y in range(2, 56, 8):
        for x in range((y // 8 % 2) * 8 - 8, W, 16):
            cv.rect(x, y, 15, 7, '#4a2b2c')
    cv.rect(44, 12, 72, 46, '#7a6a66')
    cv.rect(40, 9, 80, 5, '#a08c80')
    cv.rect(54, 22, 52, 36, '#140c10')
    flame(cv, t, 80, 53, 18, 26, 4)
    cv.line([(64, 55), (94, 50)], '#6b4028', 4)
    cv.line([(66, 50), (96, 55)], '#7d4c30', 4)
    cv.rect(0, 57, W, 7, '#5a3326')
    for x in (50, 106):
        cv.rect(x, 3, 3, 6, '#d8c7a8')
        cv.disc(x + 1, 1 + math.sin((t * 4 + x) * TAU) * .6, 1, '#ffd257')
    cv.rect(72, 2, 16, 7, '#c9a227')
    cv.rect(74, 4, 12, 3, '#2f5266')


def sleeping_cat(cv, t):
    cv.rect(0, 0, W, H, '#35506b')
    for x in range(0, W, 12):
        cv.rect(x, 0, 4, 46, '#3b5875')
    cv.rect(96, 6, 46, 30, '#ffd7a0')
    cv.sky('#f7a76c', '#ffd7a0', top=6, bottom=36) if False else None
    cv.disc(128, 16, 5, '#fff2c4')
    cv.ridge(34, 3, 3, '#7aa083') if False else None
    cv.poly([(96, 36), (96, 28), (112, 22), (126, 30), (142, 24), (142, 36)], '#7aa083')
    window_frame(cv, 96, 6, 46, 30, '#e9ded0')
    cv.rect(0, 46, W, 18, '#8a5a44')
    cv.d.ellipse([18, 45, 96, 62], fill='#b8545c')
    cv.d.ellipse([26, 48, 88, 59], fill='#c96a68')
    b = math.sin(t * TAU) * .9
    cv.d.ellipse([38, int(38 - b), 74, 55], fill='#e2a15a')
    cv.disc(40, 48, 8, '#e2a15a')
    for ex in (34, 46):
        cv.poly([(ex - 3, 43), (ex, 36), (ex + 3, 42)], '#e2a15a')
    cv.line([(36, 48), (39, 48)], '#4a2c20')
    cv.line([(43, 48), (46, 48)], '#4a2c20')
    cv.px(41, 51, '#a85a50')
    for s in range(3):
        cv.line([(54 + s * 6, 39), (56 + s * 6, 46)], '#c4803f', 2)
    wag = math.sin(t * TAU) * 3
    cv.line([(72, 52), (84, 54), (90, 49 + wag)], '#e2a15a', 4)
    for k in range(3):
        f = (t + k / 3) % 1
        x, y = 30 - f * 10, 34 - f * 22
        s = 2 + int(f * 3)
        cv.line([(x, y), (x + s, y), (x, y + s), (x + s, y + s)], mix('#ffffff', '#35506b', f))
    cv.rect(146, 44, 8, 8, '#b5651d')
    for a in (-1, 0, 1):
        cv.line([(150, 44), (150 + a * 6 + math.sin((t + a * .2) * TAU), 32 + abs(a) * 3)], '#4f7d4a', 2)


def candle_library(cv, t):
    cv.rect(0, 0, W, H, '#2a1b17')
    r = random.Random(12)
    for shelf in (20, 42):
        x = 2
        while x < W:
            w, h = r.randrange(3, 7), r.randrange(11, 18)
            c = r.choice(('#7b3b34', '#2f5a54', '#8a6d2f', '#3c4a72', '#5c3a5e', '#94603a'))
            cv.rect(x, shelf - h, w, h, mix(c, '#2a1b17', abs(x - 80) / 150))
            cv.rect(x, shelf - h + 3, w, 1, mix('#d9b66a', '#2a1b17', abs(x - 80) / 130))
            x += w + (1 if r.random() < .9 else 6)
        cv.rect(0, shelf, W, 3, '#5a3a28')
    cv.rect(0, 54, W, 10, '#6b4632')
    glow = math.sin(t * TAU * 3) * 1.2
    cv.disc(80, 40, 9 + glow * .5, '#4a2e20')
    cv.rect(77, 44, 6, 11, '#efe6cf')
    cv.rect(73, 54, 14, 2, '#c9a227')
    cv.poly([(78, 43), (80 + glow * .6, 34 - glow), (82, 43)], '#ffb347')
    cv.poly([(79, 43), (80 + glow * .3, 38), (81, 43)], '#fff1b8')
    cv.poly([(36, 55), (50, 50), (64, 55)], '#d8cfb6')
    cv.line([(50, 50), (50, 55)], '#8a7d63')
    for k in range(6):
        f = (t + k / 6) % 1
        cv.px(62 + k * 9 + math.sin((f + k) * TAU) * 4, 46 - f * 30, mix('#d9b66a', '#2a1b17', abs(f - .5) * 2))


def cafe_window(cv, t):
    cv.sky('#5a6a8a', '#8a93ab', '#b9b6c0')
    skyline(cv, t, 41, 46, 10, 30, rgb('#4a5272'), on='#ffd27a')
    for i, (c, sp) in enumerate((('#c8553d', 1), ('#3d6fb0', -1), ('#4c956c', 1))):
        x = wrap(i * 63 + sp * t * (W + 30), W + 30) - 15
        cv.d.pieslice([int(x) - 7, 33, int(x) + 7, 47], 180, 360, fill=c)
        cv.line([(x, 40), (x, 46)], '#20243a')
        cv.rect(x - 2, 46, 5, 8, '#2a2e48')
    rain(cv, t, 17, 40, '#d5dbee', 2, 0)
    cv.rect(0, 0, W, 4, '#3b2a24')
    for x in (0, 52, 104, 157):
        cv.rect(x, 0, 3, 52, '#3b2a24')
    cv.rect(0, 52, W, 12, '#4a3128')
    cv.rect(0, 52, W, 2, '#6b4a3a')
    for x, c in ((28, '#e7d8c9'), (122, '#b23a48')):
        cv.rect(x, 44, 12, 9, c)
        cv.rect(x + 12, 46, 3, 4, c)
        for k in range(3):
            f = (t + k / 3) % 1
            cv.px(x + 6 + math.sin((f * 1.5 + k / 3) * TAU) * 2.5, 42 - f * 14, mix('#ffffff', '#8a93ab', f))


# ---------------------------------------------------------------- night sky
def shooting_stars(cv, t):
    cv.sky('#060a24', '#141b4a', '#33356b')
    cv.stars(t, 2, 80, low=48)
    cv.stars(t, 41, 40, low=44, c='#aab4e8', dim='#3a4478')
    for start, x, y in ((.1, 20, 2), (.35, 96, 6), (.6, 52, 14), (.85, 120, 2)):
        f = (t - start + .18) % 1
        if f < .36:
            p = f / .36
            hx, hy = x + p * 36, y + p * 18
            for i in range(14):
                cv.px(hx - i * 2, hy - i, mix('#ffffff', '#141b4a', i / 14))
            cv.rect(hx, hy - 1, 2, 2, '#ffffff')
    cv.ridge(52, 9, 6, '#10163a')
    cv.ridge(60, 6, 13, '#070a1e')
    cv.rect(108, 46, 9, 7, '#070a1e')
    cv.rect(111, 49, 2, 2, '#ffd27a')


def clouds(cv, t, y, c, seed, speed=1, n=3):
    r = random.Random(seed)
    for i in range(n):
        x = wrap(i * (W + 40) / n + r.randrange(20) + speed * t * (W + 40), W + 40) - 20
        yy = y + r.randrange(-3, 4)
        for dx, dy, rr in ((-9, 2, 4), (0, 0, 7), (9, 2, 5), (16, 3, 3)):
            cv.disc(x + dx, yy + dy, rr, c)
        cv.rect(x - 12, yy + 3, 30, 4, c)


def moon_clouds(cv, t):
    cv.sky('#0d1033', '#26285c', '#514a7c')
    cv.stars(t, 8, 50, low=34)
    cv.disc(80, 24, 17, '#3d3f75')
    cv.disc(80, 24, 13, '#f3edd0')
    for x, y, rr in ((75, 20, 3), (85, 29, 2), (84, 18, 1)):
        cv.disc(x, y, rr, '#d8d0ac')
    clouds(cv, t, 30, '#3b3968', 3, 1, 3)
    clouds(cv, t, 46, '#24254e', 5, 1, 4)
    cv.ridge(58, 4, 9, '#0d1030')
    for x in range(6, W, 17):
        cv.pine(x + (x % 5), 62, 10 + x % 7, '#080a22')


def aurora(cv, t):
    cv.sky('#04081c', '#0b1b33', '#123048')
    cv.stars(t, 14, 50, low=36)
    for k, (c, base, amp) in enumerate((('#1f9d77', 24, 8), ('#4de2a3', 18, 7), ('#8a63d2', 14, 5))):
        for x in range(0, W):
            y = base + amp * math.sin(x / 26 + k * 2 + t * TAU) + 3 * math.sin(x / 9 - t * TAU * 2 + k)
            ln = 9 + 6 * math.sin(x / 13 + k + t * TAU)
            for i in range(int(ln)):
                if i < ln * .35 or BAYER[int(y + i) % 4][x % 4] < 16 * (1 - i / ln):
                    cv.px(x, y + i, mix(c, '#0b1b33', i / ln * .8))
    cv.ridge(50, 10, 21, '#d9e4f2')
    cv.ridge(58, 6, 2, '#0a1426')
    for x in range(4, W, 13):
        cv.pine(x, 64, 9 + (x * 7) % 6, '#050b18')


def fireflies(cv, t):
    cv.sky('#0f1f3a', '#1f4a52', '#3f6b4e')
    cv.disc(24, 12, 6, '#f1e9c4')
    cv.ridge(40, 8, 17, '#1d4038')
    cv.ridge(50, 5, 23, '#12291f')
    r = random.Random(3)
    for x in range(0, W, 2):
        h = r.randrange(5, 15)
        sway = math.sin((t + x / 60) * TAU) * 2
        cv.line([(x, 64), (x + sway, 64 - h)], '#0a1a12')
    for _ in range(22):
        x, y, p = r.randrange(W), r.randrange(24, 56), r.random()
        xx = x + 6 * math.sin((t + p) * TAU)
        yy = y + 3 * math.cos((t * 2 + p) * TAU)
        v = math.sin((t * 2 + p * 3) * TAU)
        if v > 0:
            cv.px(xx, yy, '#f8ff9a')
            if v > .7:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    cv.px(xx + dx, yy + dy, '#8fae4a')


def lighthouse(cv, t):
    cv.sky('#0a1030', '#1c2b59', '#46527f', bottom=42)
    cv.stars(t, 19, 30, low=20)
    ang = math.sin(t * TAU) * .5
    for side in (-1, 1):
        ex = 40 + side * 140
        cv.poly([(40, 13), (ex, 13 + ang * 40 - 7), (ex, 13 + ang * 40 + 7)], '#4a5a86' if side == 1 else '#35446f')
    cv.sky('#1b3359', '#0a1530', top=42)
    for y in range(44, 64, 4):
        for x in range(-12, W, 14):
            xx = x + wrap(t * 14 + y * 5, 14)
            cv.rect(xx, y, 5, 1, '#41628f')
    cv.poly([(8, 64), (20, 46), (58, 44), (74, 64)], '#141427')
    cv.poly([(33, 46), (36, 18), (44, 18), (47, 46)], '#e9e4da')
    for y in (24, 34):
        cv.rect(35, y, 11, 4, '#c0453e')
    cv.rect(35, 10, 10, 8, '#232340')
    cv.rect(37, 11, 6, 5, '#ffe58a')
    cv.poly([(33, 10), (40, 5), (47, 10)], '#c0453e')


# ---------------------------------------------------------------- space
def ringed_planet(cv, t):
    cv.rect(0, 0, W, H, '#0b0a20')
    cv.stars(t, 30, 70, low=64, dim='#3c3a66')
    cx, cy = 80, 32
    cv.d.arc([cx - 40, cy - 11, cx + 40, cy + 11], 180, 360, fill='#8d7ac0', width=3)
    cv.disc(cx, cy, 20, '#d98e5a')
    for i, c in enumerate(('#e8b27a', '#b86f4e', '#e8b27a', '#c47b52')):
        y = cy - 12 + i * 7
        for x in range(cx - 20, cx + 21):
            yy = int(y + 1.5 * math.sin((x / 16 + t) * TAU))
            if (x - cx) ** 2 + (yy - cy) ** 2 < 390:
                cv.rect(x, yy, 1, 2, c)
    cv.d.arc([cx - 40, cy - 11, cx + 40, cy + 11], 0, 180, fill='#b9a6ec', width=3)
    a = t * TAU
    mx, my = cx + 52 * math.cos(a), cy + 18 * math.sin(a)
    if not (math.sin(a) < 0 and abs(mx - cx) < 20):
        cv.disc(mx, my, 3, '#cfd3e6')


def warp(cv, t):
    cv.rect(0, 0, W, H, '#07061a')
    r = random.Random(44)
    for _ in range(80):
        a, p, c = r.random() * TAU, r.random(), r.choice(('#ffffff', '#9ecbff', '#c7a6ff'))
        f = (p + t) % 1
        d = 4 + f * f * 100
        x, y = 80 + math.cos(a) * d, 32 + math.sin(a) * d * .55
        tail = 1 + f * 9
        cv.line([(x, y), (x - math.cos(a) * tail, y - math.sin(a) * tail * .55)], mix('#07061a', c, min(1, f * 1.6)))


def rocket(cv, t):
    cv.sky('#0b0e2c', '#262d63', '#7b5d8f')
    r = random.Random(7)
    for _ in range(45):
        x, y = r.randrange(W), r.randrange(H)
        cv.px(x, wrap(y + t * H, H), '#aab4e8')
    bob = math.sin(t * TAU * 2) * 1.2
    x, y = 80, 16 + bob
    for k in range(10):
        f = (t * 2 + k / 10) % 1
        cv.disc(x + math.sin((k + f) * TAU) * 6 * f, y + 30 + f * 26, 2 + f * 4, mix('#f4e3d0', '#262d63', f))
    flame_len = 9 + 3 * math.sin(t * TAU * 6)
    cv.poly([(x - 4, y + 24), (x, y + 24 + flame_len), (x + 4, y + 24)], '#ff9d3c')
    cv.poly([(x - 2, y + 24), (x, y + 20 + flame_len), (x + 2, y + 24)], '#ffe58a')
    cv.poly([(x - 6, y + 8), (x, y - 8), (x + 6, y + 8)], '#d1495b')
    cv.rect(x - 6, y + 8, 13, 16, '#eceff7')
    cv.poly([(x - 6, y + 16), (x - 12, y + 26), (x - 6, y + 24)], '#d1495b')
    cv.poly([(x + 6, y + 16), (x + 12, y + 26), (x + 6, y + 24)], '#d1495b')
    cv.disc(x, y + 13, 3, '#3f7fb5')


def moon_base(cv, t):
    cv.rect(0, 0, W, H, '#05060f')
    cv.stars(t, 51, 60, low=40, dim='#353a55')
    cv.disc(124, 17, 12, '#3b7dd8')
    off = t * 24
    for dx, dy, rr in ((-6, -3, 4), (4, 4, 5), (10, -6, 3)):
        x = 112 + wrap(dx + 12 + off, 24)
        if (x - 124) ** 2 + (dy) ** 2 < 90:
            cv.disc(x, 17 + dy, rr - 1, '#4fae72')
    cv.ridge(46, 4, 27, '#8e92a3')
    for x, y, rr in ((22, 55, 6), (68, 59, 4), (138, 54, 5), (104, 61, 3)):
        cv.d.ellipse([x - rr, y - 2, x + rr, y + 2], fill='#6d7185')
    for x, w in ((38, 26), (70, 16)):
        cv.d.pieslice([x, 48 - w // 2, x + w, 48 + w // 2], 180, 360, fill='#d7dbe8')
        for wx in range(x + 4, x + w - 3, 6):
            cv.rect(wx, 44, 3, 3, '#ffd27a')
    cv.rect(62, 45, 10, 3, '#b9bed0')
    cv.line([(96, 47), (96, 30)], '#b9bed0')
    cv.d.arc([90, 24, 102, 34], 20 + int(math.sin(t * TAU) * 40), 200 + int(math.sin(t * TAU) * 40), fill='#d7dbe8', width=2)
    cv.px(96, 29, '#ff5a5a' if (t * 2) % 1 < .5 else '#551111')


def comet(cv, t):
    cv.sky('#08091f', '#171245', '#2c1c52')
    cv.stars(t, 61, 70, low=64, dim='#3b3770')
    x, y = 112 + 4 * math.sin(t * TAU), 22 + 2 * math.cos(t * TAU)
    r = random.Random(5)
    for _ in range(170):
        p, s = r.random(), r.uniform(-1, 1)
        f = (p + t) % 1
        d = f * 90
        cv.px(x - d, y + d * .34 + s * (1 + d * .14), mix('#e8fbff', '#171245', f) if r.random() < .6 else mix('#77c9ff', '#171245', f))
    cv.disc(x, y, 5, '#8fd8ff')
    cv.disc(x, y, 3, '#ffffff')


# ---------------------------------------------------------------- mountains
def bird(cv, x, y, up, c):
    cv.line([(x - 3, y - (1 if up else -1)), (x, y), (x + 3, y - (1 if up else -1))], c)


def sunrise_range(cv, t):
    cv.sky('#5a6fb0', '#e58f8a', '#ffc98a', '#ffe7b0', bottom=62)
    cv.disc(58, 34, 10, '#fff4c8')
    clouds(cv, t, 12, '#f5b7a8', 9, 1, 3)
    cv.ridge(36, 16, 31, '#8d6a9e')
    cv.ridge(48, 12, 32, '#5d4a80')
    cv.ridge(58, 8, 33, '#332b55')
    for i in range(4):
        x = wrap(i * 11 + t * (W + 60), W + 60) - 30
        bird(cv, x, 16 + (i % 2) * 5 + math.sin((t + i / 4) * TAU) * 2, (t * 6 + i / 3) % 1 < .5, '#332b55')


def peak(cv, x, base, h, w, body, cap):
    cv.poly([(x - w, base), (x, base - h), (x + w, base)], body)
    s = h * .34
    ws = w * .34
    cv.poly([(x - ws, base - h + s), (x, base - h), (x + ws, base - h + s), (x + ws * .4, base - h + s * .7), (x, base - h + s * 1.1), (x - ws * .5, base - h + s * .75)], cap)


def snow_peaks(cv, t):
    cv.sky('#35508a', '#6f8fc4', '#c8d8ee')
    peak(cv, 34, 56, 34, 40, '#6676a6', '#eef3ff')
    peak(cv, 118, 58, 44, 52, '#54648f', '#f7faff')
    peak(cv, 74, 62, 26, 36, '#3f4d74', '#e3ebfb')
    cv.rect(0, 58, W, 6, '#e3ebfb')
    for x in (8, 17, 25, 138, 148, 155):
        cv.pine(x, 61, 11 + x % 4, '#23334f')
    snow(cv, t, 71, 90, drift=4)


def lake_mirror(cv, t):
    cv.sky('#2f6f9f', '#86b9d0', '#e8e0c8', bottom=36)
    clouds(cv, t, 9, '#f6f2e6', 2, 1, 3)
    peak(cv, 48, 36, 24, 34, '#56708a', '#f2f6fa')
    peak(cv, 112, 36, 28, 40, '#466079', '#f2f6fa')
    for x in range(0, W, 6):
        cv.pine(x, 37, 6 + (x * 5) % 6, '#1f4a44')
    top = cv.im.crop((0, 4, W, 36)).transpose(Image.FLIP_TOP_BOTTOM)
    cv.rect(0, 36, W, 28, '#5a90a8')
    for y in range(28):
        dx = round(1.6 * math.sin((t * 2 + y / 6) * TAU) * min(1, y / 6))
        row = top.crop((0, y, W, y + 1))
        cv.im.paste(row, (dx, 36 + y))
    for x in range(0, W):
        for y in range(36, 64):
            cv.px(x, y, mix(cv.im.getpixel((x, y)), '#16405c', .35))
    cv.rect(0, 36, W, 1, '#cfe3e8')


def volcano(cv, t):
    cv.sky('#2a1538', '#6a2546', '#c2503f')
    for k in range(9):
        f = (t + k / 9) % 1
        cv.disc(80 + math.sin((f + k) * TAU) * 5 + f * 26, 20 - f * 24, 3 + f * 8, mix('#8a6a7a', '#2a1538', f * .7))
    cv.poly([(18, 64), (70, 20), (90, 20), (142, 64)], '#2b1a2c')
    glow = .5 + .5 * math.sin(t * TAU * 2)
    cv.rect(71, 19, 19, 3, mix('#ff7a2f', '#ffd257', glow))
    for path in ([(76, 21), (73, 32), (66, 40), (60, 52), (48, 64)], [(84, 21), (88, 34), (96, 42), (99, 55), (108, 64)]):
        cv.line(path, '#e2541e', 2)
        total = len(path) - 1
        for k in range(4):
            f = (t + k / 4) % 1 * total
            i = min(int(f), total - 1)
            a, b, u = path[i], path[i + 1], f - i
            cv.rect(a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u, 2, 2, '#ffd257')
    for k in range(14):
        f = (t * 2 + k / 14) % 1
        cv.px(80 + (k - 7) * f * 3.4, 19 - math.sin(f * math.pi) * (8 + k % 5 * 2) + f * 6, '#ffb347')


def balloons(cv, t):
    cv.sky('#3f86c4', '#8cc4e0', '#f4e3b8')
    clouds(cv, t, 40, '#ffffff', 15, 1, 3)
    cv.ridge(52, 6, 41, '#7ba26a')
    cv.ridge(59, 4, 42, '#4f7a4e')
    for x, y, r, c1, c2, p in ((34, 22, 11, '#d1495b', '#f4a259', 0), (94, 30, 8, '#3d5a80', '#98c1d9', .4), (132, 14, 6, '#6a4c93', '#e5b3fe', .7)):
        yy = y + math.sin((t + p) * TAU) * 3
        cv.disc(x, yy, r, c1)
        cv.d.chord([x - r // 2, int(yy - r), x + r // 2, int(yy + r)], 0, 360, fill=c2)
        cv.poly([(x - r * .8, yy + r * .55), (x, yy + r * 1.5), (x + r * .8, yy + r * .55)], c1)
        for s in (-2, 2):
            cv.line([(x + s, yy + r * 1.3), (x + s * .6, yy + r * 1.8)], '#4a3728')
        cv.rect(x - 2, yy + r * 1.8, 5, 3, '#6b4a30')


# ---------------------------------------------------------------- forest
def misty_pines(cv, t):
    cv.sky('#9fbcb8', '#d8e2d2', '#f0ead0')
    cv.disc(124, 14, 7, '#fff8da')
    for depth, (c, base, h) in enumerate((('#7fa49a', 40, 16), ('#537d73', 50, 22), ('#2c5249', 64, 30))):
        r = random.Random(80 + depth)
        x = -4
        while x < W + 4:
            cv.pine(x, base + r.randrange(4), h - r.randrange(8), c)
            x += r.randrange(5, 10)
        cv.rect(0, base, W, 64 - base, c)
        if depth < 2:
            for k in range(4):
                xx = wrap(k * 55 + (1 if depth else -1) * t * 220 + depth * 30, 220) - 40
                for i in range(46):
                    for j in range(5):
                        if BAYER[j % 4][i % 4] < 7 - abs(j - 2) * 2:
                            cv.px(xx + i, base - 3 + j, '#dfe9e0')


def autumn_path(cv, t):
    cv.sky('#f2c58a', '#f6dfae', '#e9e0b4')
    cv.ridge(40, 6, 91, '#c9964f')
    cv.rect(0, 46, W, 18, '#a86a34')
    cv.poly([(68, 46), (90, 46), (128, 64), (30, 64)], '#d9b37a')
    r = random.Random(6)
    for x in (10, 30, 52, 108, 132, 152):
        h = 24 + r.randrange(16)
        cv.rect(x - 1, 54 - h // 2, 3, h // 2 + 4, '#5a3a22')
        c = r.choice(('#b9421f', '#d9711f', '#c99a1e', '#9a2f2a'))
        for _ in range(9):
            cv.disc(x + r.randrange(-9, 10), 54 - h + r.randrange(-2, 14), r.randrange(4, 7), mix(c, '#f0b13c', r.random() * .5))
    for _ in range(34):
        x, y, p = r.randrange(W), r.randrange(H), r.random()
        yy = wrap(y + t * H, H)
        xx = x + 6 * math.sin((t * 2 + p) * TAU)
        cv.rect(xx, yy, 2 if (t * 4 + p) % 1 < .5 else 1, 1 if (t * 4 + p) % 1 < .5 else 2, r.choice(('#b9421f', '#e0901f', '#8f2a1f')))


def campfire(cv, t):
    cv.sky('#0b1330', '#1b2a52', '#2f4664')
    cv.stars(t, 33, 45, low=30)
    cv.ridge(44, 6, 55, '#152a38')
    for x in (6, 20, 34, 128, 144, 156):
        cv.pine(x, 52, 30 + x % 9, '#0a1a24')
    cv.rect(0, 50, W, 14, '#1c2c28')
    cv.d.ellipse([52, 44, 110, 62], fill='#3a3a2a')
    cv.poly([(116, 56), (132, 34), (150, 56)], '#b5533c')
    cv.poly([(128, 56), (132, 42), (137, 56)], '#ffcf6e')
    flame(cv, t, 80, 54, 9, 17, 8)
    cv.line([(70, 56), (90, 52)], '#6b4028', 3)
    cv.line([(70, 52), (90, 56)], '#7d4c30', 3)
    cv.rect(52, 46, 7, 9, '#3f4f7a')
    cv.disc(55, 42, 3, '#e8b08a')
    cv.line([(58, 48), (68, 44)], '#8a6a48')


def waterfall(cv, t):
    cv.sky('#a8d8e8', '#e4f2e2', bottom=26)
    cv.rect(0, 14, W, 50, '#34563e')
    cv.poly([(0, 64), (0, 8), (30, 14), (58, 24), (62, 64)], '#4a5a50')
    cv.poly([(160, 64), (160, 6), (132, 16), (102, 24), (96, 64)], '#3f5048')
    cv.rect(62, 22, 34, 32, '#8ac8dc')
    r = random.Random(3)
    for _ in range(90):
        x, y, s = r.randrange(63, 95), r.randrange(32), r.choice((2, 3))
        yy = 22 + wrap(y + t * 32 * s, 32)
        cv.rect(x, yy, 1, r.randrange(2, 5), '#e9fbff' if r.random() < .5 else '#63a9c6')
    cv.rect(0, 52, W, 12, '#3f8aa6')
    for k in range(18):
        f = (t * 2 + k / 18) % 1
        cv.disc(62 + (k * 11) % 36 + math.sin((f + k) * TAU) * 2, 54 - f * 6, 2.5 * (1 - f) + .5, '#e9fbff')
    for y in (58, 61):
        for x in range(0, W, 18):
            cv.rect(x + wrap(t * 18 + y * 3, 18), y, 5, 1, '#8ac8dc')
    for x, y, rr in ((16, 14, 11), (34, 18, 8), (146, 12, 12), (126, 20, 8), (6, 24, 9)):
        cv.disc(x, y, rr, '#2f6b45')
        cv.disc(x - 2, y - 3, rr * .5, '#4a8a55')


def bamboo(cv, t):
    cv.sky('#f3e9c8', '#cfe0b0', '#8fb98a')
    r = random.Random(13)
    for depth, c, node in ((0, '#9cbf8e', '#86a97a'), (1, '#5f9a58', '#467a42'), (2, '#2f6b3a', '#1f4a28')):
        for i in range(8 - depth * 2):
            x = r.randrange(W)
            sway = math.sin((t + r.random()) * TAU) * (1 + depth)
            w = 2 + depth
            cv.line([(x, 66), (x + sway, -2)], c, w)
            for y in range(r.randrange(8, 16), 62, 15):
                xx = x + sway * (66 - y) / 68
                cv.rect(xx - w / 2 - .5, y, w + 2, 1, node)
                if r.random() < .55:
                    d = r.choice((-1, 1))
                    f = math.sin((t + y / 30) * TAU) * 1.5
                    cv.poly([(xx, y), (xx + d * 7, y - 3 + f), (xx + d * 13, y + f), (xx + d * 6, y + 1 + f)], c)


# ---------------------------------------------------------------- ocean
def waves_at_dusk(cv, t):
    cv.sky('#33306a', '#8f4f7e', '#f08a6a', '#ffd08a', bottom=34)
    cv.disc(108, 30, 10, '#fff0b8')
    cv.sky('#4f5a94', '#1d2a57', top=34)
    for i, y in enumerate(range(36, 64, 4)):
        amp = 1 + i * .4
        for x in range(W):
            yy = y + amp * math.sin(x / (9 + i * 2) + (t * TAU if i % 2 else -t * TAU) + i)
            cv.px(x, yy, mix('#f7b98a', '#8fa6e0', i / 7) if math.sin(x / 5 + i * 2 + t * TAU) > 0 else '#33447a')
    for y in range(35, 54, 2):
        w = 18 - (y - 35) // 2 + 4 * math.sin((t * 2 + y / 7) * TAU)
        cv.rect(108 - w / 2, y, w, 1, '#ffd08a')


def fish(cv, x, y, d, c, c2, size):
    cv.d.ellipse([int(x - size), int(y - size * .55), int(x + size), int(y + size * .55)], fill=c)
    cv.poly([(x - d * size, y), (x - d * (size + 4), y - 3), (x - d * (size + 4), y + 3)], c2)
    cv.px(x + d * (size - 2), y - 1, '#10182a')
    cv.rect(x - 1, y - size * .5, 2, size, c2)


def aquarium(cv, t):
    cv.sky('#2a86b8', '#15577f', '#0d3552')
    cv.rect(0, 56, W, 8, '#c9a86a')
    r = random.Random(9)
    for _ in range(30):
        cv.px(r.randrange(W), r.randrange(57, 64), '#8f7446')
    for x in (10, 22, 36, 118, 142, 154):
        h = 14 + r.randrange(20)
        pts = [(x + math.sin((t + i / 8 + x / 50) * TAU) * i * .7, 58 - i * h / 6) for i in range(7)]
        cv.line(pts, r.choice(('#2f9e6a', '#57b36b', '#c45a8a')), 2)
    for y, d, p, c, c2, s in ((16, 1, 0, '#ff9d3c', '#ffd257', 8), (34, -1, .35, '#f0527a', '#ffb0c4', 6), (26, 1, .7, '#8fe3ff', '#3f9fd0', 5), (45, -1, .1, '#ffe066', '#f0a83c', 4)):
        x = wrap(d * t * (W + 40) + p * (W + 40), W + 40) - 20
        fish(cv, x, y + math.sin((t * 2 + p) * TAU) * 2, d, c, c2, s)
    for k in range(14):
        f = (t + k / 14) % 1
        cv.d.ellipse([int(62 + k % 3 * 24 + math.sin((f * 2 + k) * TAU) * 2), int(58 - f * 58), int(64 + k % 3 * 24 + math.sin((f * 2 + k) * TAU) * 2), int(60 - f * 58)], outline='#bfeaff')


def sailboat(cv, t):
    cv.sky('#6fb7dd', '#bfe2ea', '#f3efd4', bottom=40)
    clouds(cv, t, 10, '#ffffff', 25, 1, 3)
    cv.poly([(96, 40), (116, 31), (134, 36), (150, 33), (160, 40)], '#6a9a80')
    cv.sky('#3f95b8', '#1e5f84', top=40)
    for y in range(43, 64, 4):
        for x in range(-16, W, 16):
            cv.rect(x + wrap(t * 16 * (1 if y % 8 < 4 else -1) + y * 7, 16), y, 6, 1, '#8fd0de')
    bob = math.sin(t * TAU) * 1.5
    x = 58
    cv.line([(x, 14 + bob), (x, 44 + bob)], '#5a3a28')
    cv.poly([(x - 2, 16 + bob), (x - 2, 40 + bob), (x - 22, 40 + bob)], '#fffaf0')
    cv.poly([(x + 2, 20 + bob), (x + 2, 40 + bob), (x + 18, 40 + bob)], '#f2d0b0')
    cv.poly([(x - 24, 43 + bob), (x + 22, 43 + bob), (x + 14, 50 + bob), (x - 16, 50 + bob)], '#b5443a')
    cv.poly([(x, 14 + bob), (x + 8 + math.sin(t * TAU * 3) * 1.5, 16 + bob), (x, 18 + bob)], '#d1495b')


def jellyfish(cv, t):
    cv.sky('#16245a', '#0c1440', '#060a26')
    r = random.Random(4)
    for _ in range(60):
        x, y = r.randrange(W), r.randrange(H)
        cv.px(x, wrap(y - t * H, H), '#3f5a96')
    for x, y, s, c, p in ((40, 22, 13, '#d58cff', 0), (102, 30, 10, '#6fe0ff', .4), (136, 16, 7, '#ff9ecb', .7)):
        beat = math.sin((t * 2 + p) * TAU)
        yy = y + beat * 2.5
        w, h = s + beat * 2, s * .8 - beat * 1.5
        for k in range(5):
            tx = x - s * .7 + k * s * .35
            pts = [(tx + math.sin((t * 2 + p + i / 7 + k / 5) * TAU) * i * .55, yy + i * 4) for i in range(7)]
            cv.line(pts, mix(c, '#0c1440', .45))
        cv.d.pieslice([int(x - w), int(yy - h), int(x + w), int(yy + h)], 180, 360, fill=c)
        cv.rect(x - w, yy - 1, w * 2 + 1, 2, mix(c, '#ffffff', .4))
        cv.disc(x - w * .35, yy - h * .5, 2, mix(c, '#ffffff', .6))


def palm_beach(cv, t):
    cv.sky('#ff8fa3', '#ffc3a0', '#ffe6b0', bottom=36)
    cv.disc(40, 28, 9, '#fff3c4')
    cv.sky('#4fb8c4', '#2b8ca8', top=36, bottom=50)
    for y in (39, 43, 47):
        for x in range(-14, W, 14):
            cv.rect(x + wrap(t * 14 + y * 3, 14), y, 5, 1, '#bfeef0')
    cv.rect(0, 50, W, 14, '#f0d9a4')
    edge = 50 + math.sin(t * TAU) * 2.5
    for x in range(W):
        cv.rect(x, 49, 1, max(1, edge - 49 + math.sin(x / 8 + t * TAU) * 1.5), '#e8fbf8')
    sway = math.sin(t * TAU) * 2
    trunk = [(128, 62), (125, 46), (118 + sway * .5, 30), (110 + sway, 18)]
    cv.line(trunk, '#7a4f30', 4)
    top = trunk[-1]
    for a in (200, 235, 275, 320, 355, 25, 160):
        rad = math.radians(a)
        mid = (top[0] + math.cos(rad) * 14, top[1] + math.sin(rad) * 9 - 3)
        end = (top[0] + math.cos(rad) * 27 + sway, top[1] + math.sin(rad) * 16 + 6)
        cv.poly([top, mid, end, (mid[0], mid[1] + 4)], '#2f7d55' if a % 2 else '#4a9a60')
    cv.disc(top[0] + 2, top[1] + 3, 2, '#6b4028')


# ---------------------------------------------------------------- retro computing
def crt_terminal(cv, t):
    cv.rect(0, 0, W, H, '#20242c')
    cv.rect(0, 52, W, 12, '#4a3b33')
    cv.rect(30, 3, 92, 48, '#cfc8b2')
    cv.rect(35, 7, 82, 38, '#071108')
    cv.rect(64, 51, 24, 3, '#a8a18e')
    cv.rect(38, 56, 76, 6, '#cfc8b2')
    for x in range(41, 111, 5):
        cv.rect(x, 57, 3, 2, '#8d8672')
    r = random.Random(7)
    lines = [(r.choice((0, 0, 6, 12)), [r.randrange(2, 9) for _ in range(r.randrange(2, 5))]) for _ in range(12)]
    step = int(t * 12)
    for row in range(7):
        indent, words = lines[(row + step) % 12]
        x, y = 39 + indent, 10 + row * 5
        for i, w in enumerate(words):
            if x + w * 2 > 112:
                break
            cv.rect(x, y, w * 2, 2, '#4de874' if i else '#b9ffc9')
            x += w * 2 + 3
    if (t * 6) % 1 < .5:
        cv.rect(39, 45 - 4, 3, 3, '#c8ffd4')
    # a mug, a plant and the screen's glow
    cv.rect(132, 42, 10, 11, '#d1495b')
    cv.rect(142, 45, 3, 5, '#d1495b')
    for k in range(3):
        f = (t + k / 3) % 1
        cv.px(136 + 2 * math.sin((f + k) * TAU), 40 - f * 10, mix('#d8dee9', '#20242c', f))
    cv.rect(10, 44, 12, 9, '#b5653b')
    for dx, dy in ((-4, -6), (0, -10), (5, -7), (2, -4)):
        sway = math.sin(t * TAU + dx) * .8
        cv.line([(16, 44), (16 + dx + sway, 44 + dy)], '#4f9e63', 2)
    cv.px(115, 48, '#4de874')


def oscilloscope(cv, t):
    cv.rect(0, 0, W, H, '#1b211f')
    cv.rect(8, 6, 112, 52, '#06130f')
    for x in range(8, 121, 14):
        cv.line([(x, 6), (x, 57)], '#123026')
    for y in range(6, 59, 13):
        cv.line([(8, y), (119, y)], '#123026')
    for k, c, f1, amp in ((1, '#3aa57a', 2, 9), (0, '#8dffd0', 1, 18)):
        pts = [(x, 32 + amp * math.sin((x - 8) / 112 * TAU * (3 - k) + t * TAU * f1) * math.sin((x - 8) / 112 * math.pi)) for x in range(9, 119, 2)]
        cv.line(pts, c)
    cv.rect(126, 6, 28, 52, '#3a423f')
    for i, y in enumerate((17, 33, 49)):
        cv.disc(140, y, 6, '#c9cfc8')
        a = math.sin((t + i / 3) * TAU) * 2.2 - math.pi / 2
        cv.line([(140, y), (140 + math.cos(a) * 5, y + math.sin(a) * 5)], '#1b211f')
    cv.px(130, 54, '#ff6a5a' if (t * 2) % 1 < .5 else '#555522')


def cassette(cv, t):
    cv.sky('#f28f5c', '#d35d6e', '#6a4c93')
    cv.rect(34, 6, 92, 52, '#2b2a3a')
    cv.rect(39, 10, 82, 30, '#f3ead6')
    cv.rect(39, 14, 82, 4, '#d1495b')
    cv.rect(39, 19, 82, 3, '#f4a259')
    cv.rect(56, 24, 48, 13, '#2b2a3a')
    for cx, rr in ((64, 6), (96, 6)):
        cv.disc(cx, 30, rr, '#f3ead6')
        for k in range(3):
            a = t * TAU + k * TAU / 3
            cv.line([(cx, 30), (cx + math.cos(a) * 5, 30 + math.sin(a) * 5)], '#2b2a3a', 2)
    cv.rect(73, 27, 14, 7, '#6b5a4a')
    cv.poly([(50, 58), (55, 45), (105, 45), (110, 58)], '#44425a')
    for x in (62, 72, 88, 98):
        cv.disc(x, 52, 2, '#15141f')
    for i in range(14):
        x = 4 + (i % 7) * 4 + (i // 7) * 128
        h = 4 + 16 * abs(math.sin((t * 2 + i * .23) * math.pi))
        cv.rect(x, 58 - h, 3, h, '#ffe08a')


def synth_grid(cv, t):
    cv.sky('#14062e', '#4a1060', '#c2307a', bottom=36)
    cv.stars(t, 77, 30, low=18)
    cv.disc(80, 30, 17, '#ffb14a')
    cv.disc(80, 24, 11, '#ffd86b')
    for y in range(28, 36, 3):
        cv.rect(60, y + int(t * 3) % 3, 40, 1, '#c2307a')
    cv.ridge(36, 0, 1, '#0d0524')
    cv.poly([(0, 36), (18, 22), (30, 30), (46, 36)], '#220b45')
    cv.poly([(112, 36), (134, 20), (148, 30), (160, 24), (160, 36)], '#220b45')
    cv.rect(0, 36, W, 1, '#ff5fd2')
    for k in range(6):
        f = (k + t) / 6
        y = 36 + f * f * 28
        cv.line([(0, y), (W, y)], mix('#4a1060', '#ff5fd2', f))
    for x in range(-12, 13):
        cv.line([(80 + x * 6, 36), (80 + x * 34, 64)], '#8a2ea0')


def boot_screen(cv, t):
    cv.rect(0, 0, W, H, '#4a7c86')
    for y in range(0, H, 2):
        for x in range((y // 2) % 2, W, 4):
            cv.px(x, y, '#427079')
    cv.rect(0, 0, W, 7, '#ece7da')
    for x, w in ((6, 6), (18, 16), (40, 14), (60, 12)):
        cv.rect(x, 2, w, 3, '#2b2a26')
    cv.rect(33, 13, 96, 42, '#15140f')
    cv.rect(31, 11, 96, 42, '#ece7da')
    for y in range(13, 19, 2):
        cv.rect(33, y, 92, 1, '#8c887b')
    cv.rect(35, 13, 6, 5, '#ece7da')
    cv.rect(36, 14, 4, 3, '#2b2a26')
    cv.rect(70, 13, 18, 5, '#ece7da')
    cv.rect(74, 24, 10, 12, '#2b2a26')
    cv.rect(76, 26, 6, 5, '#9fd8d0')
    cv.rect(73, 37, 12, 2, '#2b2a26')
    cv.rect(50, 43, 58, 6, '#2b2a26')
    cv.rect(51, 44, 56, 4, '#ece7da')
    cv.rect(51, 44, 56 * min(1, t * 1.15), 4, '#2b2a26')
    for i, x in enumerate((6, 6)):
        y = 14 + i * 17
        cv.rect(x, y, 12, 11, '#ece7da')
        cv.rect(x + 3, y, 6, 4, '#2b2a26')
        cv.rect(x - 1, y + 13, 14, 3, '#ece7da')
    cv.rect(142, 46, 10, 13, '#ece7da')
    cv.rect(140, 43, 14, 3, '#ece7da')
    a = t * TAU
    cv.poly([(100 + 26 * math.sin(a), 28), (100 + 26 * math.sin(a), 38), (103 + 26 * math.sin(a), 35), (106 + 26 * math.sin(a), 37)], '#15140f')


# ---------------------------------------------------------------- atmosphere and abstract
def desert(cv, t):
    cv.sky('#e8745a', '#f6a96b', '#ffdca0', bottom=62)
    cv.disc(110, 24, 13 + math.sin(t * TAU) * .6, '#fff1c0')
    for y in (27, 31, 35):
        for x in range(96, 126):
            if math.sin(x / 3 + t * TAU * 2 + y) > .7:
                cv.px(x, y, '#f6a96b')
    cv.ridge(44, 8, 61, '#d9885a')
    cv.ridge(54, 8, 62, '#b8633f')
    cv.ridge(62, 5, 63, '#8f4a34')
    for x, h in ((24, 20), (140, 14)):
        cv.rect(x, 56 - h, 4, h, '#3f6b4a')
        cv.rect(x - 5, 56 - h + 6, 5, 3, '#3f6b4a')
        cv.rect(x - 5, 56 - h + 1, 3, 6, '#3f6b4a')
        cv.rect(x + 4, 56 - h + 9, 5, 3, '#3f6b4a')
        cv.rect(x + 6, 56 - h + 4, 3, 6, '#3f6b4a')
    x = wrap(t * (W + 20), W + 20) - 10
    y = 55 - abs(math.sin(t * TAU * 5)) * 6
    for k in range(3):
        a = t * TAU * 6 + k
        cv.d.arc([int(x - 4), int(y - 4), int(x + 4), int(y + 4)], int(math.degrees(a)), int(math.degrees(a)) + 230, fill='#6b4a2a')


def windmill(cv, t):
    cv.sky('#77b5e0', '#cfe8f2', '#fdf3d0')
    clouds(cv, t, 12, '#ffffff', 35, 1, 3)
    cv.ridge(44, 7, 71, '#9fc46a')
    cv.ridge(55, 6, 72, '#6f9e4a')
    cv.poly([(102, 58), (106, 24), (118, 24), (122, 58)], '#efe3cf')
    cv.poly([(104, 25), (112, 16), (120, 25)], '#a8483c')
    cv.rect(109, 48, 6, 10, '#6b4a30')
    for k in range(4):
        a = t * TAU / 4 * 1 + k * TAU / 4
        ex, ey = 112 + math.cos(a) * 24, 27 + math.sin(a) * 24
        nx, ny = -math.sin(a) * 5, math.cos(a) * 5
        cv.poly([(112 + math.cos(a) * 6, 27 + math.sin(a) * 6), (ex, ey), (ex + nx, ey + ny), (112 + math.cos(a) * 6 + nx, 27 + math.sin(a) * 6 + ny)], '#fffdf6')
        cv.line([(112, 27), (ex, ey)], '#5a3a28')
    cv.disc(112, 27, 2, '#5a3a28')
    r = random.Random(2)
    for _ in range(70):
        x, y = r.randrange(W), r.randrange(52, 64)
        cv.px(x + math.sin((t + x / 40) * TAU) * 1.2, y, r.choice(('#ffd257', '#f0527a', '#ffffff', '#e8883c')))


def koi_pond(cv, t):
    cv.rect(0, 0, W, H, '#1f5a5c')
    r = random.Random(8)
    for _ in range(120):
        cv.px(r.randrange(W), r.randrange(H), '#2a6a68')
    for p, cx, cy, rx, ry, d, c, spot in ((0, 62, 32, 36, 18, 1, '#f4f1e8', '#e2552f'), (.5, 102, 34, 32, 17, -1, '#f08a2c', '#fff3e0'), (.25, 88, 30, 48, 22, 1, '#e8c23c', '#c05a20')):
        a = (t * d + p) * TAU
        for i in range(10):
            aa = a - d * i * .085
            x, y = cx + rx * math.cos(aa), cy + ry * math.sin(aa)
            wig = math.sin((t * 4 - i / 6) * TAU) * i * .22
            size = 4.2 - abs(i - 2) * .42
            if size > .5:
                cv.disc(x + wig * math.cos(aa), y + wig * math.sin(aa), size, spot if i in (2, 5) else c)
    for x, y, rr, p in ((20, 14, 12, 0), (142, 50, 14, .3), (130, 10, 8, .6), (28, 54, 9, .8)):
        yy = y + math.sin((t + p) * TAU)
        cv.d.pieslice([x - rr, int(yy - rr * .6), x + rr, int(yy + rr * .6)], 25, 345, fill='#4f9a55')
        cv.disc(x + 2, yy - 2, 2, '#ffb3d0')
    for k, (x, y) in enumerate(((50, 12), (114, 52), (80, 46))):
        f = (t + k / 3) % 1
        cv.d.ellipse([int(x - f * 12), int(y - f * 6), int(x + f * 12), int(y + f * 6)], outline=mix('#bfe8e0', '#1f5a5c', f))


def lava_lamp(cv, t):
    cv.sky('#2a1440', '#4a1f5c', '#2a1440')
    for lx, c, glow, seed in ((34, '#ff6a4a', '#5a1f48', 1), (80, '#ffd23f', '#4a3060', 2), (126, '#4ae0c0', '#2a3a68', 3)):
        cv.poly([(lx - 9, 6), (lx + 9, 6), (lx + 14, 52), (lx - 14, 52)], glow)
        r = random.Random(seed)
        for _ in range(4):
            p, rr = r.random(), r.uniform(3, 6.5)
            y = 29 + 19 * math.sin((t + p) * TAU)
            x = lx + 4 * math.sin((t * 2 + p * 3) * TAU)
            cv.d.ellipse([int(x - rr), int(y - rr * 1.2), int(x + rr), int(y + rr * 1.2)], fill=c)
        cv.d.ellipse([lx - 11, 46, lx + 11, 54], fill=c)
        cv.d.ellipse([lx - 6, 5, lx + 6, 10], fill=c)
        cv.rect(lx - 10, 3, 21, 4, '#c9c4d8')
        cv.poly([(lx - 15, 52), (lx + 15, 52), (lx + 10, 62), (lx - 10, 62)], '#c9c4d8')


def clockwork(cv, t):
    cv.rect(0, 0, W, H, '#2b2620')

    def gear(x, y, r, teeth, speed, c):
        a0 = t * TAU / teeth * speed
        pts = []
        for i in range(teeth * 4):
            a = a0 + i * TAU / (teeth * 4)
            rr = r + (3 if i % 4 in (0, 1) else 0)
            pts.append((x + math.cos(a) * rr, y + math.sin(a) * rr))
        cv.poly(pts, c)
        cv.disc(x, y, r * .62, mix(c, '#2b2620', .45))
        for k in range(4):
            a = t * TAU / teeth * speed + k * TAU / 4
            cv.line([(x, y), (x + math.cos(a) * r * .8, y + math.sin(a) * r * .8)], c, 3)
        cv.disc(x, y, 2.5, '#e8d9a8')
    gear(34, 40, 20, 14, 2, '#b08d46')
    gear(68, 20, 13, 9, -3, '#8a8f98')
    gear(98, 42, 17, 12, 2, '#a5663c')
    gear(128, 22, 14, 10, -2, '#b08d46')
    gear(150, 52, 10, 8, 2, '#8a8f98')
    gear(6, 8, 10, 8, -2, '#a5663c')


def rain_window(cv, t):
    cv.sky('#1c2a48', '#35476a', '#5a6a88')
    r = random.Random(15)
    for _ in range(16):
        x, y, rr = r.randrange(W), r.randrange(8, 60), r.randrange(3, 8)
        c = r.choice(('#ffcc66', '#ff7a7a', '#7ac8ff', '#b0ffb0'))
        v = .55 + .15 * math.sin((t + r.random()) * TAU)
        cv.disc(x, y, rr, mix('#35476a', c, v * .6))
        cv.disc(x, y, rr * .55, mix('#35476a', c, v))
    for _ in range(46):
        x, y = r.randrange(W), r.randrange(H)
        cv.px(x, y, '#cfe0ff')
        cv.px(x, y + 1, '#7f95c0')
    for k in range(7):
        x = 10 + k * 22 + r.randrange(8)
        f = (t + r.random()) % 1
        y = f * 80 - 8
        for i in range(int(min(y + 8, 22))):
            if i % 3:
                cv.px(x + math.sin((y - i) / 6) * 1.2, y - i, mix('#cfe0ff', '#35476a', i / 22))
        cv.disc(x + math.sin(y / 6) * 1.2, y, 1.6, '#e8f2ff')


# ---------------------------------------------------------------- school
def chalkboard(cv, t):
    cv.rect(0, 0, W, H, '#d9c4a0')
    cv.rect(12, 5, 136, 44, '#8b5e3c')
    cv.rect(16, 9, 128, 36, '#24503f')
    chalk = '#e8f2ea'
    cv.line([(24, 38), (24, 14)], chalk)
    cv.line([(24, 38), (70, 38)], chalk)
    pts = [(24 + i * 2, 38 - ((i - 11) ** 2) * .17 - 2) for i in range(int(2 + ((t + .8) % 1) * 21))]
    cv.line(pts, '#ffe08a')
    for i, w in enumerate((30, 22, 36, 18)):
        x = 84
        for k in range(w // 6):
            cv.rect(x + k * 7, 15 + i * 7, 5 if (k + i) % 3 else 3, 2, chalk)
    cv.rect(132, 40, 7, 2, '#f7a6b0')
    cv.rect(0, 53, W, 11, '#9c6b45')
    cv.disc(30, 53, 5, '#d1495b')
    cv.rect(30, 45, 1, 4, '#5a3d2b')
    cv.rect(31, 45, 3, 2, '#4f9e63')
    for i, c in enumerate(('#3f7f8c', '#d7b04a', '#7a5ea8')):
        cv.rect(112 - i, 58 - i * 4, 28, 4, c)


def lab_bench(cv, t):
    cv.rect(0, 0, W, H, '#1d3143')
    for x in range(0, W, 16):
        cv.rect(x, 0, 1, 46, '#243b50')
    for y in range(6, 46, 13):
        cv.rect(0, y, W, 1, '#243b50')
    cv.rect(0, 50, W, 14, '#5b6b7a')
    cv.rect(0, 50, W, 2, '#8494a3')
    def flask(cx, liquid, level, seed):
        cv.poly([(cx - 4, 24), (cx + 4, 24), (cx + 4, 32), (cx + 16, 50), (cx - 16, 50), (cx - 4, 32)], '#8fb4c9')
        cv.poly([(cx - 3, 25), (cx + 3, 25), (cx + 3, 33), (cx + 14, 49), (cx - 14, 49), (cx - 3, 33)], '#2b4358')
        half = 3 + int((49 - level - 33) * -.7) if level < 33 else int((level - 33) * .7) + 3
        cv.poly([(cx - min(half, 13), level), (cx + min(half, 13), level), (cx + 14, 49), (cx - 14, 49)], liquid)
        cv.rect(cx - 5, 22, 11, 2, '#b9d4e3')
        r = random.Random(seed)
        for _ in range(9):
            dx, p = r.randrange(-6, 7), r.random()
            f = (t + p) % 1
            cv.px(cx + dx + math.sin((f * 2 + p) * TAU), 48 - f * (48 - level + 14), mix('#ffffff', liquid, f * .7))
    flask(40, '#3fd0a4', 40, 1)
    flask(84, '#c86bd6', 37, 2)
    flask(128, '#f2a93b', 42, 3)


def school_bus(cv, t):
    cv.sky('#7ec4ea', '#cfeaf5', '#fbe2b4', bottom=46)
    clouds(cv, t, 10, '#ffffff', 5, speed=1)
    cv.ridge(42, 6, 9, '#7fae6b')
    for i in range(5):
        x = wrap(i * 40 - t * 200, 200) - 20
        cv.rect(x + 3, 34, 3, 12, '#6b4a33')
        cv.disc(x + 4, 31, 7, '#4f8a4c')
    cv.rect(0, 46, W, 18, '#4b4f58')
    for i in range(6):
        cv.rect(wrap(i * 32 - t * 192, 192) - 16, 55, 14, 2, '#f4f1e8')
    y = 29 + (1 if (t * 8) % 1 < .5 else 0)
    cv.rect(52, y, 56, 20, '#f7b731')
    cv.rect(108, y + 7, 9, 13, '#f7b731')
    cv.rect(52, y + 12, 65, 2, '#2d2a26')
    for x in range(56, 100, 9):
        cv.rect(x, y + 3, 7, 7, '#bfe4f5')
    cv.rect(100, y + 3, 6, 15, '#bfe4f5')
    for x in (64, 104):
        cv.disc(x, y + 20, 5, '#1d1d22')
        cv.disc(x, y + 20, 2, '#aab0bb')
        cv.px(x + 2 * math.cos(t * TAU * 3), y + 20 + 2 * math.sin(t * TAU * 3), '#ffffff')


def globe_desk(cv, t):
    cv.sky('#2a2440', '#4a3556', '#7a4a5e')
    cv.rect(0, 48, W, 16, '#5c3b2e')
    cv.rect(0, 48, W, 2, '#80543f')
    cx, cy = 80, 25
    cv.disc(cx, cy, 20, '#c9973f')
    cv.disc(cx, cy, 18, '#3b82c4')
    r = random.Random(4)
    for _ in range(26):
        lon, lat, size = r.random(), r.uniform(-.85, .85), r.randrange(2, 5)
        a = (lon + t) % 1 * TAU
        if math.cos(a) > .15:
            half = math.sqrt(max(0, 1 - lat * lat)) * 17
            cv.disc(cx + math.sin(a) * half, cy + lat * 17, size * math.cos(a), '#5cae6b')
    cv.rect(cx - 2, cy + 19, 4, 5, '#c9973f')
    cv.rect(cx - 12, cy + 23, 24, 3, '#c9973f')
    for x, hs in ((12, (20, 24, 17, 22)), (122, (22, 18, 25, 19, 23))):
        for i, h in enumerate(hs):
            cv.rect(x + i * 6, 48 - h, 5, h, ('#b8483f', '#3f7f8c', '#d7b04a', '#7a5ea8', '#4f8a5c')[i])
            cv.rect(x + i * 6 + 1, 48 - h + 4, 3, 1, '#f4ecd8')


# ---------------------------------------------------------------- animals and small things
def snow_fox(cv, t):
    cv.sky('#20335c', '#4d6a94', '#9fb6cf', bottom=48)
    cv.ridge(38, 8, 12, '#5f7ba0')
    for x, h in ((12, 24), (24, 18), (134, 26), (148, 20)):
        cv.pine(x, 50, h, '#1f3a47')
    cv.rect(0, 48, W, 16, '#e8eff8')
    cv.ridge(52, 3, 2, '#f6f9fd')
    o, w, dk = '#e0732f', '#f7f3ea', '#3a2a26'
    tail = math.sin(t * TAU * 2) * 3
    cv.poly([(66, 50), (52, 45 + tail), (46, 49 + tail), (56, 56)], o)
    cv.disc(48, 48 + tail, 3, w)
    cv.poly([(64, 55), (68, 40), (86, 38), (92, 55)], o)
    cv.poly([(80, 40), (86, 24), (90, 33), (98, 33), (102, 24), (105, 41), (94, 48)], o)
    cv.poly([(84, 40), (94, 47), (104, 40), (94, 43)], w)
    cv.poly([(87, 28), (88, 33), (90, 33)], dk)
    cv.poly([(101, 28), (99, 33), (100, 34)], dk)
    blink = (t % 1) > .9
    for x in (89, 98):
        cv.rect(x, 39 if blink else 38, 2, 1 if blink else 2, dk)
    cv.rect(93, 44, 2, 2, dk)
    for x in (70, 84):
        cv.rect(x, 53, 5, 3, dk)
    snow(cv, t, 3, 55, drift=2)


def whale(cv, t):
    cv.sky('#0c4a6e', '#0a3355', '#06192f')
    for i in range(4):
        x = 20 + i * 40 + 3 * math.sin((t + i / 4) * TAU)
        cv.line([(x, 0), (x - 14, 40)], '#1a6286')
    bob = math.sin(t * TAU) * 2.5
    body, belly = '#4f86b5', '#b8d8ea'
    cv.poly([(52, 30 + bob), (34, 24 + bob - math.sin(t * TAU) * 5), (38, 33 + bob), (32, 42 + bob + math.sin(t * TAU) * 5), (54, 36 + bob)], body)
    cv.d.ellipse([48, int(18 + bob), 122, int(48 + bob)], fill=body)
    cv.d.chord([58, int(22 + bob), 120, int(47 + bob)], 25, 155, fill=belly)
    cv.poly([(80, 40 + bob), (72, 54 + bob + math.sin(t * TAU) * 3), (92, 42 + bob)], '#3f6f9a')
    cv.rect(108, 29 + bob, 3, 3, '#0d1b2a')
    cv.line([(104, 38 + bob), (120, 36 + bob)], '#2d5578')
    r = random.Random(8)
    for _ in range(26):
        x, p = r.randrange(W), r.random()
        f = (t + p) % 1
        cv.px(x + math.sin((f + p) * TAU) * 2, H - f * H, '#7fc3df')
    for k in range(4):
        f = (t * 1 + k / 4) % 1
        cv.px(114 + math.sin((f + k) * TAU) * 2, 18 + bob - f * 18, '#d6f1ff')


def ducklings(cv, t):
    cv.sky('#bfe3f2', '#e8f4ee', bottom=24)
    cv.ridge(18, 4, 5, '#8dbb6e')
    cv.sky('#4f9db5', '#2f6f8f', top=22)
    for i in range(11):
        y = 25 + i * 4
        x = wrap(i * 47 + t * W, W)
        cv.rect(x, y, 9, 1, '#8cc7d6')
    def duck(x, y, s, body):
        cv.d.ellipse([int(x), int(y), int(x + 14 * s), int(y + 8 * s)], fill=body)
        cv.disc(x + 12 * s, y - 1 * s, 4 * s, body)
        cv.rect(x + 15 * s, y - 1 * s, 4 * s, 2 * s, '#f08a3c')
        cv.px(x + 13 * s, y - 2 * s, '#20202a')
        cv.line([(x - 2, y + 8 * s + 1), (x + 14 * s, y + 8 * s + 1)], '#8cc7d6')
    bob = lambda k: math.sin((t * 2 + k) * TAU) * 1.2
    duck(96, 32 + bob(0), 1.6, '#f4f1e8')
    for i, x in enumerate((68, 46, 24)):
        duck(x, 40 + bob(.2 * (i + 1)), .9, '#f7d34f')
    for x in (8, 148):
        for k in range(3):
            cv.line([(x + k * 3, 64), (x + k * 3 + math.sin((t + k / 3) * TAU) * 2, 40 + k * 5)], '#4f7f45')
            cv.rect(x + k * 3 - 1, 38 + k * 5, 3, 6, '#7a4f2e')


def butterflies(cv, t):
    cv.sky('#9fd3f0', '#d9f0f4', '#fff0cf', bottom=54)
    cv.disc(132, 13, 7, '#ffe28a')
    cv.ridge(44, 7, 14, '#8fc46f')
    cv.ridge(54, 5, 3, '#6aa84f')
    r = random.Random(6)
    for _ in range(70):
        x, y = r.randrange(W), r.randrange(46, 62)
        sway = round(math.sin((t + x / 40) * TAU))
        cv.rect(x + sway, y, 2, 2, r.choice(('#f06fa0', '#ffd24f', '#ffffff', '#b98ae8')))
        cv.px(x, y + 2, '#4f8a3c')
    for i, (c, x0, y0) in enumerate((('#f08a3c', 34, 24), ('#7a6fe0', 82, 18), ('#f06fa0', 118, 30))):
        x = x0 + 12 * math.sin((t + i / 3) * TAU)
        y = y0 + 6 * math.sin((t * 2 + i / 5) * TAU)
        w = 2 + 4 * abs(math.cos((t * 4 + i / 3) * TAU / 2 * 2))
        for sx in (-1, 1):
            cv.poly([(x, y), (x + sx * w, y - 5), (x + sx * w, y - 1)], c)
            cv.poly([(x, y), (x + sx * w * .8, y + 4), (x + sx * w * .3, y + 4)], mix(c, '#ffffff', .35))
        cv.line([(x, y - 3), (x, y + 3)], '#3a2a2a')


def ramen(cv, t):
    cv.rect(0, 0, W, H, '#3a1f2b')
    for x in range(0, W, 20):
        cv.rect(x + 2, 0, 16, 17 + int(math.sin((t + x / 80) * TAU)), '#8f2f3c')
        cv.rect(x + 8, 6, 4, 5, '#f4e4c4')
    cv.rect(0, 46, W, 18, '#8a5a3b')
    cv.rect(0, 46, W, 2, '#ab7650')
    cv.d.chord([44, 14, 116, 60], 0, 180, fill='#d9d5cc')
    cv.rect(44, 36, 73, 3, '#b8483f')
    cv.d.ellipse([44, 30, 116, 42], fill='#f4efe4')
    cv.d.ellipse([49, 32, 111, 41], fill='#d98b35')
    for k in range(5):
        cv.line([(58 + k * 6 + i * 2, 36 + math.sin(i + k) * 1.6) for i in range(6)], '#f7dc8a')
    cv.d.ellipse([60, 32, 72, 38], fill='#ffffff')
    cv.disc(66, 35, 2, '#f2a93b')
    cv.rect(90, 30, 12, 6, '#2f5a3a')
    cv.line([(96, 36), (126, 12)], '#c9973f', 2)
    cv.line([(102, 36), (134, 16)], '#c9973f', 2)
    for k, x in enumerate((64, 80, 96)):
        for i in range(10):
            f = (t + i / 10 + k / 3) % 1
            cv.px(x + 3 * math.sin((f * 2 + k) * TAU), 30 - f * 24, mix('#f4efe4', '#3a1f2b', f))


def record_player(cv, t):
    cv.sky('#2b1d3f', '#4b2a55', '#6d3a5c')
    cv.rect(30, 8, 100, 52, '#8a5a3b')
    cv.rect(30, 8, 100, 3, '#ab7650')
    cx, cy = 70, 35
    cv.disc(cx, cy, 23, '#14141a')
    for rr in (19, 15, 11):
        cv.d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], outline='#2b2b36')
    cv.disc(cx, cy, 7, '#e8a33d')
    a = t * TAU
    cv.rect(cx + 4 * math.cos(a) - 1, cy + 4 * math.sin(a) - 1, 2, 2, '#7a2f3a')
    for off in (0, math.pi):
        cv.line([(cx + 10 * math.cos(a + off), cy + 10 * math.sin(a + off)), (cx + 21 * math.cos(a + off + .25), cy + 21 * math.sin(a + off + .25))], '#4a4a5c')
    cv.disc(114, 18, 5, '#c9ccd6')
    cv.line([(114, 18), (106, 34), (90, 40)], '#c9ccd6', 2)
    cv.rect(87, 39, 6, 4, '#e8e4d8')
    for i, x in enumerate((112, 120)):
        cv.disc(x, 52, 3, '#d9d5cc')
    for k in range(3):
        f = (t + k / 3) % 1
        x, y = 136 + 5 * math.sin((f + k) * TAU) + k * 5, 50 - f * 42
        c = mix('#ffd27a', '#4b2a55', f)
        cv.disc(x, y, 2, c)
        cv.line([(x + 2, y), (x + 2, y - 7), (x + 5, y - 5)], c)


def cherry_blossom(cv, t):
    cv.sky('#f7b9c8', '#fbd7d2', '#fdeee0')
    cv.disc(118, 24, 13, '#fff6e8')
    cv.ridge(50, 9, 16, '#c98fa6')
    cv.ridge(58, 4, 7, '#8f6b7c')
    trunk = '#5a3a3a'
    cv.line([(18, 64), (24, 40), (20, 24)], trunk, 5)
    cv.line([(24, 40), (44, 22), (62, 18)], trunk, 3)
    cv.line([(22, 30), (6, 14)], trunk, 3)
    r = random.Random(9)
    for x0, y0, n in ((8, 12, 40), (24, 18, 55), (46, 18, 45), (64, 15, 35), (38, 8, 30)):
        for _ in range(n):
            x, y = x0 + r.gauss(0, 7), y0 + r.gauss(0, 4)
            cv.disc(x, y, r.choice((1, 2)), r.choice(('#f48fb1', '#f8bbd0', '#ffffff', '#ec6f9b')))
    for _ in range(34):
        x, y, p = r.randrange(W), r.randrange(H), r.random()
        cv.rect(wrap(x + t * W * .5 * 0 + 6 * math.sin((t + p) * TAU), W), wrap(y + t * H, H), 2, 1, '#e86a97')


def stargazer(cv, t):
    cv.sky('#050a1f', '#17235a', '#4a3f77')
    cv.stars(t, 23, 90, low=44)
    band = random.Random(3)
    for _ in range(240):
        x = band.randrange(W)
        cv.px(x, 34 - x * .18 + band.gauss(0, 4), band.choice(('#8f8fd0', '#c6b8f0', '#6a6ab0')))
    cv.ridge(56, 7, 19, '#0b1030')
    dk = '#05070f'
    cv.line([(98, 52), (104, 40), (110, 52)], '#c9d2ea', 1)
    cv.line([(104, 40), (104, 52)], '#c9d2ea', 1)
    cv.line([(94, 46), (118, 29)], '#c9d2ea', 4)
    cv.disc(119, 28, 3, '#8fb4ff')
    cv.disc(84, 39, 4, dk)
    cv.poly([(79, 56), (81, 43), (88, 43), (92, 50), (88, 56)], dk)
    for x, y in ((140, 10),):
        r = 1 + int((math.sin(t * TAU * 2) + 1))
        cv.line([(x - r, y), (x + r, y)], '#ffffff')
        cv.line([(x, y - r), (x, y + r)], '#ffffff')


SCENES = [
    ('School', [('chalkboard', 'Chalkboard', chalkboard), ('lab-bench', 'Lab bench', lab_bench), ('school-bus', 'School bus', school_bus), ('globe-desk', 'Turning globe', globe_desk)]),
    ('Animals', [('snow-fox', 'Snow fox', snow_fox), ('whale', 'Whale', whale), ('ducklings', 'Ducklings', ducklings), ('butterflies', 'Butterflies', butterflies)]),
    ('City', [('rainy-street', 'Neon rain', rainy_street), ('rooftops', 'Rooftop night', rooftops), ('sunset-bridge', 'Bridge at sunset', sunset_bridge), ('snowy-town', 'Snow in town', snowy_town), ('night-train', 'Night train', night_train)]),
    ('Cozy rooms', [('study-desk', 'Study desk', study_desk), ('fireplace', 'Fireplace', fireplace), ('sleeping-cat', 'Sleeping cat', sleeping_cat), ('candle-library', 'Candlelit shelves', candle_library), ('cafe-window', 'Café window', cafe_window)]),
    ('Night sky', [('shooting-stars', 'Shooting stars', shooting_stars), ('moon-clouds', 'Moon and clouds', moon_clouds), ('aurora', 'Aurora', aurora), ('fireflies', 'Fireflies', fireflies), ('lighthouse', 'Lighthouse', lighthouse)]),
    ('Space', [('ringed-planet', 'Ringed planet', ringed_planet), ('warp', 'Warp speed', warp), ('rocket', 'Lift-off', rocket), ('moon-base', 'Moon base', moon_base), ('comet', 'Comet', comet)]),
    ('Mountains', [('sunrise-range', 'Sunrise range', sunrise_range), ('snow-peaks', 'Snow peaks', snow_peaks), ('lake-mirror', 'Mirror lake', lake_mirror), ('volcano', 'Volcano', volcano), ('balloons', 'Balloons', balloons)]),
    ('Forest', [('misty-pines', 'Misty pines', misty_pines), ('autumn-path', 'Autumn path', autumn_path), ('campfire', 'Campfire', campfire), ('waterfall', 'Waterfall', waterfall), ('bamboo', 'Bamboo', bamboo)]),
    ('Ocean', [('dusk-waves', 'Waves at dusk', waves_at_dusk), ('aquarium', 'Aquarium', aquarium), ('sailboat', 'Sailboat', sailboat), ('jellyfish', 'Jellyfish', jellyfish), ('palm-beach', 'Palm beach', palm_beach)]),
    ('Retro computing', [('crt-terminal', 'Green screen', crt_terminal), ('oscilloscope', 'Oscilloscope', oscilloscope), ('cassette', 'Cassette', cassette), ('synth-grid', 'Synth horizon', synth_grid), ('boot-screen', 'Desktop startup', boot_screen)]),
    ('Atmosphere', [('desert', 'Desert noon', desert), ('windmill', 'Windmill', windmill), ('koi-pond', 'Koi pond', koi_pond), ('rain-glass', 'Rain on glass', rain_window)]),
    ('Abstract', [('lava-lamp', 'Lava lamps', lava_lamp), ('clockwork', 'Clockwork', clockwork)]),
    ('Treats and tunes', [('ramen', 'Ramen', ramen), ('record-player', 'Record player', record_player), ('cherry-blossom', 'Cherry blossom', cherry_blossom), ('stargazer', 'Stargazer', stargazer)]),
]


def render(fn):
    frames = []
    for i in range(FRAMES):
        cv = Canvas()
        fn(cv, i / FRAMES)
        frames.append(cv.im)
    # one palette for the whole loop, so still areas do not shimmer and stay cheap to store
    sheet = Image.new('RGB', (W, H * len(frames)))
    for i, f in enumerate(frames):
        sheet.paste(f, (0, i * H))
    palette = sheet.quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    return [f.quantize(palette=palette, dither=Image.Dither.NONE) for f in frames]


def main():
    os.makedirs(OUT, exist_ok=True)
    only = set(sys.argv[1:])
    total = 0
    for _, scenes in SCENES:
        for name, _title, fn in scenes:
            if only and name not in only:
                continue
            frames = render(fn)
            gif = os.path.join(OUT, name + '.gif')
            frames[0].save(gif, save_all=True, append_images=frames[1:], duration=MS, loop=0, optimize=True, disposal=1)
            still = os.path.join(OUT, name + '.png')
            frames[0].save(still, optimize=True)
            total += os.path.getsize(gif) + os.path.getsize(still)
    print(sum(len(s) for _, s in SCENES), 'scenes,', total // 1024, 'KB written')


if __name__ == '__main__':
    main()
