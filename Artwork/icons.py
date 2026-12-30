#!/usr/bin/env python3
"""The app icons, drawn here and written as Icon Composer documents (.icon): layered vector artwork, with a ground of its own for Dark. iOS makes
Tinted and Clear out of the same layers.
  python3 -I Artwork/icons.py            writes NexusMobile/App/Icons, the list in Swift
  python3 -I Artwork/icons.py sheet DIR  renders every icon in every look with Apple's ictool, for looking at
  python3 -I Artwork/icons.py pictures   the pictures the galleries show (Shared/Sources/NexusArt/Icons)
"""
import json, math, os, re, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'NexusMobile/App/Icons')

# MARK: Drawing. Everything is on a square of 1024.
def g(*parts, **kw): return '<g' + attrs(kw) + '>' + ''.join(parts) + '</g>'
def attrs(kw): return ''.join(f' {k.replace("_", "-")}="{v}"' for k, v in kw.items() if v is not None)
def circle(x, y, r, fill='#ffffff', **kw): return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}"{attrs(kw)}/>'
def ellipse(x, y, a, b, fill='#ffffff', **kw): return f'<ellipse cx="{x}" cy="{y}" rx="{a}" ry="{b}" fill="{fill}"{attrs(kw)}/>'
def rect(x, y, w, h, r=0, fill='#ffffff', **kw): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}"{attrs(kw)}/>'
def path(d, fill='#ffffff', **kw): return f'<path d="{d}" fill="{fill}"{attrs(kw)}/>'
def line(d, color='#ffffff', w=40, **kw): return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"{attrs(kw)}/>'
def turn(a, x=512, y=512): return f'rotate({a} {x} {y})'
def grad(i, a, b, x1=0, y1=0, x2=0, y2=1): return f'<defs><linearGradient id="{i}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient></defs>'
def star(x, y, r, inner=.42, n=5, turn_=-90): 
    p = []
    for i in range(n * 2):
        a = math.radians(turn_ + i * 180 / n); k = r if i % 2 == 0 else r * inner; p.append(f'{x + k * math.cos(a):.1f} {y + k * math.sin(a):.1f}')
    return 'M' + 'L'.join(p) + 'Z'
def spark(x, y, r): k = r * .16; return f'M{x} {y-r}Q{x+k} {y-k} {x+r} {y}Q{x+k} {y+k} {x} {y+r}Q{x-k} {y+k} {x-r} {y}Q{x-k} {y-k} {x} {y-r}Z'
def around(n, f, x=512, y=512, start=0): return ''.join(g(f, transform=turn(start + i * 360 / n, x, y)) for i in range(n))
def pixels(rows, colors, size=None, top=None):
    """A picture in letters: one path for each color, so that no seams show."""
    w, h = max(map(len, rows)), len(rows); s = size or 640 // max(w, h); x0 = (1024 - w * s) / 2; y0 = (1024 - h * s) / 2 if top is None else top; out = {}
    for y, r in enumerate(rows):
        x = 0
        while x < len(r):
            c = r[x]; n = 1
            while x + n < len(r) and r[x + n] == c: n += 1
            if c not in ' .': out.setdefault(c, []).append(f'M{x0 + x * s:g} {y0 + y * s:g}h{n * s}v{s}h{-n * s}z')
            x += n
    return ''.join(path(''.join(d), colors[c]) for c, d in out.items())

# MARK: The icons. Layers are named from the front to the back; `flat` layers are drawn without glass.
ICONS = []
class Layer:
    def __init__(s, art, dark=None, glass=True, opacity=None, blend=None): s.art, s.dark, s.glass, s.opacity, s.blend = art, dark, glass, opacity, blend
def flat(art, dark=None, **kw): return Layer(art, dark, glass=False, **kw)
def icon(id, name, shelf, light, dark, *groups, themes='', clear=.35, shadow=.45, specular=True):
    groups = [q if isinstance(q, (list, tuple)) else [q] for q in groups]
    while len(groups) > 4: groups[-2:] = [[*groups[-2], *groups[-1]]]      # Icon Composer takes four at most: those at the back share one
    ICONS.append(dict(id=id, name=name, shelf=shelf, light=light, dark=dark, groups=[[x if isinstance(x, Layer) else Layer(x) for x in (q if isinstance(q, (list, tuple)) else [q])] for q in groups], themes=themes.split(), clear=clear, shadow=shadow, specular=specular))

# The mark (mark.py has it as numbers too): two stems, the slant between them, the dot. Larger here, since iOS shows it alone.
import importlib.util as _u; _m = _u.spec_from_file_location('mark_shapes', os.path.join(ROOT, 'Artwork/shapes.py')); M = _u.module_from_spec(_m); _m.loader.exec_module(M)
STEMS, SLANT, DOT = M.shapes(1.2, 512 - 512 * 1.2)
def nodes(a='#ffffff', b='#ffffff', da=None, db=None): return [Layer(path(DOT, a), dark=da and path(DOT, da)), Layer(path(STEMS, b), dark=db and path(STEMS, db))]
def links(c='#ffffff'): return path(SLANT, c)

# Classic
icon('nexus', 'Nexus', 'Classic', ('#7a6cf5', '#4a3cc0'), ('#2a2360', '#100d2a'), nodes('#ffa04d', '#ffffff'), links('#cfc8ff'))
icon('midnight', 'Midnight', 'Classic', ('#1d2750', '#090d22'), ('#111833', '#04060f'), nodes('#8fb4ff', '#5f7dff'), links('#3c4fa8'), flat(circle(210, 250, 9) + circle(790, 210, 12) + circle(860, 430, 8) + circle(160, 500, 8) + circle(330, 150, 7) + circle(512, 860, 8) + circle(880, 820, 10), opacity=.8))
icon('daylight', 'Daylight', 'Classic', ('#ffffff', '#e6e4fb'), ('#3a3660', '#17152c'), nodes('#ff8a3c', '#6a5cf0', None, '#a79dff'), links('#b9b1fa'))
icon('sunrise', 'Sunrise', 'Classic', ('#ffb45e', '#f2487b'), ('#5b2140', '#1d0b1d'), nodes('#fff3c4', '#ffffff'), links('#ffd9c9'))
icon('aurora', 'Aurora', 'Classic', ('#0f8f9c', '#143a7a'), ('#0b3c4a', '#070f26'), nodes('#eafff6', '#eafff6'), links('#b9fbe6'), [Layer(path('M-60 620C180 380 330 760 560 520S900 330 1100 470V780C900 640 760 900 520 830S160 860 -60 960Z', '#38e0a4'), opacity=.65)], clear=.6)

# School
P = '#ffcf4a'
icon('pencil', 'Pencil', 'School', ('#59c3ff', '#1f74e0'), ('#143f78', '#081a38'), g(rect(432, 170, 160, 90, 40, '#ff8fa8'), rect(432, 238, 160, 60, 0, '#dfe6ee'), rect(432, 298, 160, 380, 0, P), rect(486, 298, 52, 380, 0, '#ffe28a'), path('M432 678h160L512 866Z', '#ffe9cc'), path('M482 796h60L512 866Z', '#39322c'), transform=turn(38)))
icon('cap', 'Graduation', 'School', ('#3f6fd8', '#1d3b8f'), ('#182c60', '#080f26'), [Layer(line('M770 440V640', '#ffc93f', 26) + circle(770, 676, 40, '#ffc93f'))], path('M512 250L884 430L512 610L140 430Z', '#ffffff'), path('M300 500V672C300 740 724 740 724 672V500L512 604Z', '#c9d8ff'))
icon('backpack', 'Backpack', 'School', ('#ffd45c', '#f59a23'), ('#5a3a10', '#211405'), [Layer(rect(340, 560, 344, 210, 56, '#ff6b5e') + rect(452, 640, 120, 30, 15, '#ffd9d3'))], [Layer(path('M270 470C270 300 380 226 512 226S754 300 754 470V770A76 76 0 0 1 678 846H346A76 76 0 0 1 270 770Z', '#2f9e8f') + rect(400, 376, 224, 36, 18, '#8fe0d3'))], rect(420, 150, 184, 150, 70, 'none', stroke='#1c6f66', stroke_width=38) + rect(206, 540, 110, 220, 50, '#1c6f66') + rect(708, 540, 110, 220, 50, '#1c6f66'))
icon('flask', 'Flask', 'School', ('#8a7bff', '#5236c9'), ('#2c2168', '#0f0a28'), flat(circle(470, 640, 26, '#ffffff', opacity=.9) + circle(560, 700, 18, '#ffffff', opacity=.9) + circle(548, 590, 14, '#ffffff', opacity=.9)), path('M352 610H672L748 744A66 66 0 0 1 690 842H334A66 66 0 0 1 276 744Z', '#3ff0b5'), Layer(path('M424 190H600A30 30 0 0 1 600 250H590V440L762 742A84 84 0 0 1 690 868H334A84 84 0 0 1 262 742L434 440V250H424A30 30 0 0 1 424 190Z', '#e9e5ff'), opacity=.55), clear=.6)

# Mono
icon('ink', 'Ink', 'Mono', ('#2b2b2e', '#0c0c0e'), ('#19191b', '#000000'), nodes('#ffffff', '#ffffff'), links('#8c8c92'))
icon('paper', 'Paper', 'Mono', ('#ffffff', '#ececef'), ('#4a4a50', '#1c1c20'), nodes('#17171a', '#17171a', '#ffffff', '#ffffff'), Layer(links('#a5a5ad')))
icon('outline', 'Outline', 'Mono', ('#8d929c', '#4d525c'), ('#2e3138', '#0f1013'), ''.join(path(d, 'none', stroke='#ffffff', stroke_width=26, stroke_linejoin='round') for d in (DOT, STEMS)) + line('M424 330L586 548M438 476L600 694', '#ffffff', 26))
# Colorful
W = ['#ff5a5f', '#ff9f1c', '#ffd23f', '#3ddc84', '#29b6f6', '#7c5cff']
def arc(r, c): return f'<path d="M{512 - r} 700A{r} {r} 0 0 1 {512 + r} 700" fill="none" stroke="{c}" stroke-width="66"/>'
icon('rainbow', 'Rainbow', 'Colorful', ('#8fdcff', '#d9f3ff'), ('#1f4058', '#0c1822'), Layer(circle(236, 716, 74) + circle(330, 690, 88) + circle(404, 728, 62) + rect(180, 716, 270, 76, 38) + circle(640, 730, 60) + circle(712, 694, 84) + circle(796, 726, 66) + rect(590, 722, 262, 70, 35)), Layer(arc(340, W[0]) + arc(278, W[1]) + arc(216, W[2]) + arc(154, W[3]) + arc(92, W[4])), clear=.3)
def bit(x, y, c, a=0, k=0): return g(rect(x - 46, y - 18, 92, 36, 18, c) if k == 0 else circle(x, y, 32, c) if k == 1 else path(f'M{x-38} {y+32}L{x} {y-38}L{x+38} {y+32}Z', c) if k == 2 else path(star(x, y, 58), c), transform=turn(a, x, y))
icon('jelly', 'Jelly', 'Colorful', ('#ffd6ec', '#c6e4ff'), ('#4a2a4c', '#141f38'), flat(circle(410, 520, 34, '#1f0a26') + circle(614, 520, 34, '#1f0a26') + line('M462 604Q512 652 562 604', '#1f0a26', 26)), path('M512 214C700 214 806 372 806 546S736 826 512 826S218 720 218 546S324 214 512 214Z', '#ff7ac0'), clear=.7)

def scatter(*q): return ''.join(g(bit(x, y, c, a, k), transform=f'translate({x} {y}) scale(1.75) translate({-x} {-y})') for x, y, c, a, k in q)
icon('confetti', 'Confetti', 'Colorful', ('#6d5bff', '#c03bd6'), ('#2f2370', '#1c0a26'), Layer(scatter((330, 300, '#ffd23f', 12, 3), (560, 250, '#7dffcb', 32, 0), (780, 330, '#ff9fc0', 0, 1), (520, 500, '#ffffff', -40, 0), (740, 560, '#ffd23f', 25, 2))), Layer(scatter((250, 540, '#5fd0ff', 0, 1), (500, 740, '#ff9f6b', 12, 3), (780, 770, '#7dffcb', -28, 0), (270, 770, '#ff9fc0', 45, 0))))

# Retro
icon('floppy', 'Floppy', 'Retro', ('#5fd3c4', '#1f8f96'), ('#14474c', '#071c20'), [Layer(rect(370, 214, 290, 190, 18, '#e8edf2') + rect(560, 244, 58, 130, 12, '#4a5663')), Layer(rect(316, 530, 392, 300, 26, '#fff6e2') + rect(362, 590, 300, 24, 12, '#ff9d5c') + rect(362, 650, 300, 24, 12, '#d9cdb4') + rect(362, 710, 200, 24, 12, '#d9cdb4'))], path('M254 196H706L828 318V770A58 58 0 0 1 770 828H254A58 58 0 0 1 196 770V254A58 58 0 0 1 254 196Z', '#3b4a63'))
def reel(x): return circle(x, 500, 74, '#fff6e2') + around(6, rect(x - 9, 440, 18, 32, 4, '#5a3d6b'), x, 500) + circle(x, 500, 22, '#5a3d6b')
icon('cassette', 'Cassette', 'Retro', ('#ffc857', '#f0803c'), ('#5a3314', '#200f06'), flat(reel(380) + reel(644)), [Layer(rect(256, 396, 512, 208, 104, '#5a3d6b')), Layer(path('M352 742L392 662H632L672 742Z', '#c8b8d4'))], rect(214, 312, 596, 58, 12, '#ff6f61') + rect(214, 372, 596, 14, 6, '#ffd166'), rect(160, 262, 704, 480, 56, '#fff1d6'))
icon('terminal', 'Terminal', 'Retro', ('#d9d2bf', '#a79f88'), ('#4a463a', '#1a1813'), flat(line('M330 410L430 490L330 570', '#5dff9b', 44) + rect(480, 548, 170, 42, 8, '#5dff9b')), rect(214, 262, 596, 456, 70, '#10251b'), [Layer(rect(152, 200, 720, 580, 92, '#f4eedd')), Layer(rect(400, 780, 224, 70, 16, '#cfc7b1'))])
icon('sunset', 'Sunset Drive', 'Retro', ('#2b1055', '#ff4f8b'), ('#180830', '#7a1f56'), flat(''.join(line(f'M{512 + d * 60} 690L{512 + d * 330} 1060', '#66f0ff', 10) for d in range(-5, 6)) + ''.join(line(f'M-20 {y}H1044', '#66f0ff', 10) for y in (694, 738, 806, 906))), flat(rect(0, 690, 1024, 340, 0, '#1c0840')), grad('s', '#ffe45e', '#ff5fa2') + ''.join(path(d, 'url(#s)') for d in ['M242 480A270 270 0 0 1 782 480V500H242Z', 'M243 524H781L776 566H248Z', 'M258 594H766L752 628H272Z', 'M288 660H736L712 690H312Z']), specular=True)
icon('handheld', 'Handheld', 'Retro', ('#b7a5ff', '#7860d8'), ('#3a2d74', '#130d2c'), flat(pixels(['.#..#.', '.#..#.', '......', '#....#', '.####.'], {'#': '#24401f'}, 34, 316)), [Layer(rect(362, 262, 300, 260, 24, '#a8cf5a')), Layer(rect(352, 610, 130, 42, 12, '#3a3550') + rect(396, 566, 42, 130, 12, '#3a3550')), Layer(circle(676, 610, 40, '#e8416d') + circle(588, 660, 40, '#e8416d'))], path('M300 150H724A60 60 0 0 1 784 210V760C784 830 730 874 660 874H300A60 60 0 0 1 240 814V210A60 60 0 0 1 300 150Z', '#f3efe6'))

# Pixel. Flat on purpose, on a glass plate of its own shape would blur the squares.
def pix(id, name, light, dark, rows, colors, themes='', size=None): icon(id, name, 'Pixel', light, dark, flat(pixels(rows, colors, size)), themes=themes, shadow=.5, specular=False)
pix('pixel-cat', 'Cat', ('#8fd3ff', '#4a8df0'), ('#1c3a66', '#0a1428'), [r + r[::-1] for r in [
 '.kk.....', 'kook....', 'kopok...', 'kopookkk', 'kooooott', 'koooooot', 'kooooooo', 'koowkooo', 'kookkooo', 'kookkooo', 'kppoooon', 'koookook', '.koookko', '..kkoooo', '....kkkk']], dict(k='#2d2140', o='#ffb25e', t='#e07b2f', p='#ff9fae', w='#ffffff', n='#ff5f7e'))
pix('pixel-sword', 'Sword', ('#6b5bd2', '#33246f'), ('#271d55', '#0c0820'), [
 '............kkk', '...........kwck', '..........kwcck', '.........kwcck.', '........kwcck..', '.......kwcck...', '.kk...kwcck....', '.kgk.kwcck.....', '..kgkwcck......', '..kggcck.......', '...kggk........', '..kbkggk.......', '.kbk.kkgk......', 'krk....kk......', 'kk.............'], dict(k='#1a1330', w='#ffffff', c='#8fe3ff', g='#ffd23f', b='#b5703a', r='#ff5a6e'))
pix('pixel-potion', 'Potion', ('#2fbf9b', '#14697a'), ('#0f4549', '#05181d'), [
 '....kkkkk....', '....kbbbk....', '....kkkkk....', '.....kwk.....', '.....kgk.....', '....kwggk....', '...kwggggk...', '..kwpppppgk..', '.kwppPpppppk.', '.kpppppppPpk.', '.kppPpppppqk.', '.kppppppPqqk.', '..kppppqqqk..', '...kkkkkkk...'], dict(k='#1e1433', b='#c98a4b', w='#ffffff', g='#d6f4ff', p='#ff5fa8', P='#ffc2df', q='#c93a86'))
pix('pixel-mushroom', 'Glowcap', ('#28406b', '#0d1730'), ('#16274a', '#050a18'), [
 '.....kkkkk.....', '...kkaaaaakk...', '..kaabbaaaaak..', '.kaabbbaaaabak.', '.kaaabaaaabbbk.', 'kaaaaaaaaaaabak', 'kabbaaaabaaaaak', 'kAbbaaabbbaaAAk', 'kAAAAAAAbAAAAAk', '.kkkcckcckcckk.', '....kccccck....', '....kccccCk....', '...kcccccCCk...', '...kccccCCCk...', '....kkkkkkk....'], dict(k='#0a1226', a='#37d6c8', A='#1f9fa8', b='#eaffc2', c='#e8f4ff', C='#a9c3e6'))

# Cyberpunk
icon('neon', 'Neon', 'Cyberpunk', ('#1a0b3a', '#07031a'), ('#120728', '#030110'), Layer(line('M512 262L262 716H762Z', '#ff4fd8', 40)), Layer(line('M512 398L374 646H650Z', '#3df5ff', 32)), Layer(circle(512, 566, 34, '#fff36b')), flat(line('M512 262L262 716H762Z', '#ff4fd8', 96), opacity=.22), clear=.2, shadow=.6)
def trace(d, x, y, c): return line(d, c, 26) + circle(x, y, 34, c) + circle(x, y, 14, '#04251f')
icon('circuit', 'Circuit', 'Cyberpunk', ('#0f5c4d', '#04251f'), ('#083a31', '#02110e'), [Layer(rect(372, 372, 280, 280, 48, '#d8fff2') + circle(512, 452, 34, '#0f7a63') + circle(450, 560, 30, '#0f7a63') + circle(574, 560, 30, '#0f7a63') + line('M512 452L450 560H574Z', '#0f7a63', 16))], [Layer(trace('M430 372V270H300', 266, 270, '#4dffc3') + trace('M594 372V230', 594, 196, '#4dffc3') + trace('M652 450H790V340', 790, 306, '#4dffc3') + trace('M652 590H784', 818, 590, '#4dffc3') + trace('M560 652V780H700', 734, 780, '#4dffc3') + trace('M450 652V800', 450, 834, '#4dffc3') + trace('M372 580H250V700', 250, 734, '#4dffc3') + trace('M372 440H236', 202, 440, '#4dffc3'))])
def tower(x, w, top, c, lights): return rect(x, top, w, 1024 - top, 10, c) + ''.join(rect(x + 22 + (i % 2) * (w - 78), top + 40 + (i // 2) * 78, 34, 34, 5, lights) for i in range(8 if top < 520 else 6))
icon('skyline', 'Night City', 'Cyberpunk', ('#ff5fa2', '#3a1a7a'), ('#571f55', '#120726'), [Layer(tower(150, 170, 560, '#1c1150', '#ffe45e') + tower(430, 180, 390, '#1c1150', '#3df5ff') + tower(710, 170, 510, '#1c1150', '#ff9de0'))], Layer(rect(290, 470, 160, 600, 10, '#5a35b0') + rect(590, 610, 140, 460, 10, '#5a35b0') + rect(500, 290, 34, 120, 8, '#5a35b0'), opacity=.9), circle(650, 330, 150, '#ffe9a8'))

# Botanical
icon('monstera', 'Monstera', 'Botanical', ('#f6efe0', '#e2d3b5'), ('#2b3326', '#10140d'), [Layer(line('M512 330C508 520 512 700 470 880', '#bfe6a0', 22) + line('M510 470L372 420M510 470L650 420M508 600L352 590M508 600L668 590', '#bfe6a0', 14))], path('M512 196C450 150 330 180 262 262L388 340L216 344C180 420 178 500 196 570L372 514L214 640C250 716 320 768 392 790L446 650L452 806C470 812 554 812 572 806L578 650L632 790C704 768 774 716 810 640L652 514L828 570C846 500 844 420 808 344L636 340L762 262C694 180 574 150 512 196Z', '#2f8f57'))
icon('blossom', 'Blossom', 'Botanical', ('#bfe3ff', '#7fb8f0'), ('#25405f', '#0c1726'), [Layer(circle(512, 512, 66, '#ffd75e') + around(5, circle(512, 414, 15, '#e0567f'), start=36))], [Layer(around(5, path('M512 500C400 430 380 280 452 214L512 262L572 214C644 280 624 430 512 500Z', '#ffc2da')), dark=around(5, path('M512 500C400 430 380 280 452 214L512 262L572 214C644 280 624 430 512 500Z', '#ff9fc6')))])
icon('sunflower', 'Sunflower', 'Botanical', ('#5bc0f8', '#2a7fd4'), ('#173a5e', '#091626'), circle(512, 512, 156, '#6b3f1d') + ''.join(circle(512 + r * math.cos(a), 512 + r * math.sin(a), 11, '#b5793a') for i in range(40) for r, a in [(20 * math.sqrt(i) , i * 2.39996)]), around(12, ellipse(512, 268, 62, 130, '#ffcf33')), around(12, ellipse(512, 256, 58, 126, '#ff9f1c'), start=15))
icon('cactus', 'Cactus', 'Botanical', ('#ffc9a3', '#f58a7a'), ('#58302f', '#1e0f10'), [Layer(around(5, ellipse(512, 178, 26, 48, '#ff5fa2'), 512, 214) + circle(512, 214, 22, '#ffe27a')), flat(''.join(line(f'M{x} {y}v26', '#d6f7c9', 12) for x, y in [(470, 330), (550, 390), (470, 470), (550, 540), (470, 610), (300, 500), (724, 430)]))], path('M420 300A92 92 0 0 1 604 300V500H660V380A64 64 0 0 1 788 380V540A90 90 0 0 1 698 630H604V760H420V690H326A90 90 0 0 1 236 600V460A64 64 0 0 1 364 460V560H420Z', '#3fae6a'), path('M300 744H724L690 872A40 40 0 0 1 652 900H372A40 40 0 0 1 334 872Z', '#ffffff'))

# Cosmic
icon('saturn', 'Ringed Planet', 'Cosmic', ('#3a2a8c', '#120a3a'), ('#1f164f', '#070418'), [Layer(path('M175 640C130 560 260 520 330 505L345 560C290 580 262 600 270 622C300 690 760 540 800 440C806 412 770 410 716 412L690 362C780 345 880 350 890 410C905 540 270 790 175 640Z', '#ffd9a0'))], grad('p', '#ffb36b', '#f0567a') + circle(512, 512, 216, 'url(#p)') + path('M318 420C420 470 600 440 690 392A216 216 0 0 0 640 338C560 400 430 420 336 388Z', '#ffd3a1', opacity=.6), flat(path(spark(230, 260, 54) + spark(800, 760, 64), '#ffffff') + circle(760, 210, 13) + circle(300, 830, 12) + circle(880, 610, 9)))
icon('moon', 'Moon', 'Cosmic', ('#34509c', '#141d4a'), ('#1a2754', '#080c20'), path('M600 214A306 306 0 1 0 810 640A250 250 0 0 1 600 214Z', '#fff0c2'), flat(path(spark(700, 330, 74) + spark(820, 480, 44), '#ffffff') + circle(620, 470, 13) + circle(250, 230, 10) + circle(860, 250, 10)))
icon('rocket', 'Rocket', 'Cosmic', ('#ff7a8a', '#7a3ce0'), ('#5a2450', '#160a30'), g(circle(512, 420, 66, '#4fc8ff', stroke='#cfd9ec', stroke_width=26), path('M512 150C640 250 660 420 626 660H398C364 420 384 250 512 150Z', '#ffffff') if False else '', transform=turn(38)), g(path('M512 138C650 244 668 430 628 670H396C356 430 374 244 512 138Z', '#ffffff'), transform=turn(38)), g(path('M392 480C300 540 276 640 288 742L410 670ZM632 480C724 540 748 640 736 742L614 670Z', '#ff5a6e'), rect(430, 660, 164, 52, 14, '#c3cbe0'), path('M446 716H578C590 800 550 850 512 916C474 850 434 800 446 716Z', '#ffc93f'), transform=turn(38)))
icon('eclipse', 'Eclipse', 'Cosmic', ('#ff9a3c', '#3a0f2e'), ('#7a3a10', '#0d0410'), flat(path(spark(690, 330, 120), '#ffffff')), circle(512, 512, 236, '#12081c'), flat(circle(512, 512, 262, '#fff0c9')), flat(circle(512, 512, 330, '#ffcf7a'), opacity=.35), flat(circle(512, 512, 420, '#ffb35a'), opacity=.18), specular=True)
# Seasonal
icon('maple', 'Autumn', 'Seasonal', ('#ffd48a', '#f29b4b'), ('#54341a', '#1e1108'), Layer(line('M512 360V690M512 560L390 470M512 560L634 470M512 640L400 620M512 640L624 620', '#ffd9b0', 16)), path('M512 150L580 290L672 246L656 420L764 330L790 410L892 400L834 506L880 560L690 660L712 726L536 702V880H488V702L312 726L334 660L144 560L190 506L132 400L234 410L260 330L368 420L352 246L444 290Z', '#e2482d'))
icon('snowflake', 'Winter', 'Seasonal', ('#7fd4ff', '#3b7fe0'), ('#1a4272', '#091a33'), around(6, line('M512 512V196M512 300L432 236M512 300L592 236M512 400L450 350M512 400L574 350', '#ffffff', 38)), clear=.3)
icon('tulip', 'Spring', 'Seasonal', ('#fff0f6', '#ffd0e2'), ('#4a2a3c', '#190d15'), [Layer(path('M512 190C580 270 600 400 512 520C424 400 444 270 512 190Z', '#ff8fb8')), Layer(path('M344 236C450 260 520 360 512 530C400 530 320 430 344 236ZM680 236C574 260 504 360 512 530C624 530 704 430 680 236Z', '#f2487b'))], [Layer(path('M500 800C360 790 270 700 262 560C400 570 490 660 500 800ZM524 800C664 790 754 700 762 560C624 570 534 660 524 800Z', '#5cc27a')), Layer(line('M512 520V870', '#3a9a55', 36))])
icon('sun', 'Summer', 'Seasonal', ('#4fd0ff', '#1f8fe8'), ('#154a78', '#081b30'), circle(512, 512, 176, '#ffe066'), around(12, path('M470 262L512 150L554 262A24 24 0 0 1 530 288H494A24 24 0 0 1 470 262Z', '#ffb52e')))
icon('pumpkin', 'Pumpkin', 'Seasonal', ('#6a4bc0', '#2a1760'), ('#2c1d58', '#0d0720'), flat(path('M360 500L430 430L470 520ZM664 500L594 430L554 520ZM340 600Q512 660 684 600Q640 740 512 744Q384 740 340 600Z', '#ffe066') + path('M452 632h48v48h-48zM540 690h44v50h-44z', '#e8691f')), [Layer(ellipse(512, 570, 130, 236, '#ff9a3c')), Layer(ellipse(376, 574, 150, 226, '#f57f26') + ellipse(648, 574, 150, 226, '#f57f26'))], ellipse(270, 580, 120, 196, '#d9641a') + ellipse(754, 580, 120, 196, '#d9641a'), path('M480 350C480 280 470 240 430 206L500 176C550 220 556 290 550 350Z', '#5cc27a'))

# MARK: Writing
def rgb(h): return 'srgb:' + ','.join(f'{int(h[i:i+2], 16) / 255:.5f}' for i in (1, 3, 5)) + ',1.00000'
def ground(c): return {'linear-gradient': [rgb(c[0]), rgb(c[1])], 'orientation': {'start': {'x': .5, 'y': 0}, 'stop': {'x': .5, 'y': 1}}}
def svg(art): return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{art}</svg>'
def file_name(i): return 'Icon-' + i['id']
def write(i, where):
    d = os.path.join(where, file_name(i) + '.icon'); shutil.rmtree(d, ignore_errors=True); os.makedirs(d + '/Assets'); groups = []; mono = tinted(i)
    for n, q in enumerate(i['groups']):
        layers = []
        for m, l in enumerate(q):
            o = {'name': f'{n}-{m}', 'glass': l.glass}; looks = [{'value': f'{n}-{m}.svg'}]
            open(f'{d}/Assets/{n}-{m}.svg', 'w').write(svg(l.art))
            if l.dark: looks.append({'appearance': 'dark', 'value': f'{n}-{m}-dark.svg'}); open(f'{d}/Assets/{n}-{m}-dark.svg', 'w').write(svg(l.dark))
            looks.append({'appearance': 'tinted', 'value': f'{n}-{m}-mono.svg'}); open(f'{d}/Assets/{n}-{m}-mono.svg', 'w').write(svg(mono(l.dark or l.art)))
            o['image-name-specializations'] = looks
            if l.opacity is not None: o['opacity'] = l.opacity
            layers.append(o)
        glass = any(l.glass for l in q)
        groups.append({'layers': layers, 'shadow': {'kind': 'neutral', 'opacity': i['shadow']} if glass or not i['specular'] else {'kind': 'none', 'opacity': 0}, 'specular': glass and i['specular'], 'translucency': {'enabled': glass, 'value': i['clear']}})
    json.dump({'fill-specializations': [{'value': ground(i['light'])}, {'appearance': 'dark', 'value': ground(i['dark'])}], 'groups': groups, 'supported-platforms': {'circles': ['watchOS'], 'squares': 'shared'}}, open(d + '/icon.json', 'w'), indent=1)
    return d
def light(h): c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]; return .2126 * c[0] + .7152 * c[1] + .0722 * c[2]
def tinted(i):
    """One color can only be lighter or darker: what is brightest becomes white, the rest keeps its order and is lifted, so that red and green stay readable."""
    all_ = [c for q in i['groups'] for l in q for c in COLOR.findall(l.dark or l.art)]; top = max(map(light, all_))
    def f(m): x = min(1, light(m.group(0)) / top); v = round(255 * (x ** .5 if x > .08 else x * 2)); return '#' + f'{v:02x}' * 3      # a smile or an outline stays dark
    return lambda art: COLOR.sub(f, art)
COLOR = re.compile(r'#(?:[0-9a-fA-F]{6})\b')
LOOKS = ['Default', 'Dark', 'TintedDark', 'TintedLight', 'ClearDark', 'ClearLight']
def tool(): return os.path.join(os.path.dirname(os.environ['DEVELOPER_DIR']), 'Applications/Icon Composer.app/Contents/Executables/ictool')
def render(doc, out, look, size): 
    r = subprocess.run([tool(), doc, '--export-image', '--output-file', out, '--platform', 'iOS', '--rendition', look, '--width', str(size), '--height', str(size), '--scale', '1'], capture_output=True, text=True)
    if not os.path.exists(out): print('NOT RENDERED', doc, look, r.stdout[-300:], r.stderr[-300:])
# Which icon goes with which theme, for "Match the theme". Checked by a test against the themes there are.
THEMES = dict(p.split(':') for p in """nexus-light:daylight nexus-dark:nexus midnight:midnight rose:blossom forest:monstera ocean:aurora minimal:paper retro:floppy terminal:terminal
 paper:pencil lights-out:ink pastel:jelly y2k:jelly glass:aurora blueprint:outline brutalist:ink neon-alley:neon after-hours:neon data-core:circuit wet-glass:skyline signal-tower:skyline sky-islands:rainbow
 crystal-cave:flask side-scroller:pixel-mushroom dungeon:pixel-sword event-horizon:eclipse ringed-giant:saturn ice-moon:moon star-nursery:rocket understory:monstera hanami:blossom dahlia:tulip
 meadow:sunflower chrome:outline vector-hills:sunset desktop-95:floppy mixtape:cassette rainy-sill:monstera hearth:maple knit:snowflake lanterns:sunrise cloud-sea:sun ridgelines:maple
 northern-lake:aurora last-dune:cactus cut-paper:confetti arcade:handheld silk:tulip zen-garden:blossom red-fuji:sunrise moon-bridge:moon popup:confetti nocturne:moon marbled:pencil stained:tulip observatory:saturn overprint:jelly""".split())
SHELVES = ['Classic', 'School', 'Mono', 'Colorful', 'Retro', 'Pixel', 'Cyberpunk', 'Botanical', 'Cosmic', 'Seasonal']
def swift():
    ids = [i['id'] for i in ICONS]; assert len(ids) == len(set(ids)) and set(THEMES.values()) <= set(ids) and {i['shelf'] for i in ICONS} == set(SHELVES)
    rows = ',\n'.join(f'        .init(id: "{i["id"]}", name: "{i["name"]}", shelf: "{i["shelf"]}")' for s in SHELVES for i in ICONS if i['shelf'] == s)
    themes = ',\n'.join('        ' + ', '.join(f'"{a}": "{b}"' for a, b in list(THEMES.items())[n:n + 6]) for n in range(0, len(THEMES), 6))
    open(os.path.join(ROOT, 'Shared/Sources/NexusCore/Theme/AppIconList.swift'), 'w').write(f"""// Written by Artwork/icons.py. Do not edit.
extension AppIcons {{
    public static let all: [AppIcon] = [
{rows}
    ]
    public static let themes: [String: String] = [
{themes}
    ]
}}
""")
    y = os.path.join(ROOT, 'NexusMobile/Config/Icons.xcconfig')
    open(y, 'w').write('// Written by Artwork/icons.py. Do not edit.\nASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = ' + ' '.join(file_name(i) for i in ICONS if i['id'] != 'nexus')
        + '\n// Every layered icon brings flattened copies of itself, over two megabytes on a phone whatever is drawn. This makes them as small as they get.\nASSETCATALOG_COMPILER_OPTIMIZATION = space\n')
def pictures(ids):
    from PIL import Image
    import tempfile
    with tempfile.TemporaryDirectory() as d:
        def one(i):
            doc = write(i, d)
            for look, end in (('Default', '-icon.avif'), ('Dark', '-icon-dark.avif')):
                png = f'{d}/{i["id"]}{end}.png'; render(doc, png, look, 512); Image.open(png).convert('RGBA').save(os.path.join(ROOT, 'Shared/Sources/NexusArt/Art', i['id'] + end), quality=80, speed=4)
        with ThreadPoolExecutor(6) as p: list(p.map(one, [i for i in ICONS if not ids or i['id'] in ids]))
if __name__ == '__main__':
    what = sys.argv[1] if len(sys.argv) > 1 else ''
    if what == 'sheet':
        where = sys.argv[2]; only = sys.argv[3:]; os.makedirs(where, exist_ok=True); docs = {i['id']: write(i, where) for i in ICONS if not only or i['id'] in only}
        jobs = [(d, f'{where}/{k}-{l}.png', l, 256) for k, d in docs.items() for l in LOOKS]
        for j in jobs:
            if os.path.exists(j[1]): os.remove(j[1])
        with ThreadPoolExecutor(6) as p: list(p.map(lambda j: render(*j), jobs))
        print(len(docs), 'icons')
    elif what == 'pictures': pictures(sys.argv[2:]); print('pictures written')
    else:
        shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
        for i in ICONS: write(i, OUT)
        swift(); print(len(ICONS), 'icons written')
