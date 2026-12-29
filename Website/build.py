#!/usr/bin/env python3
"""Puts the website together: python3 -I Website/build.py [--release]. Nothing is uploaded.
pages/*.html are the texts; every page gets the same head, menu and foot. The result is in Website/site/ (not in Git). To look at it: python3 -m http.server 8090 --bind 127.0.0.1 -d Website/site
--release refuses while anything is still marked as the owner's to fill in."""
import html, json, os, re, shutil, sys
from html.parser import HTMLParser
W = os.path.dirname(os.path.abspath(__file__)); OUT = W + '/site'; R = os.path.dirname(W)
NAV = [('looks', 'Worlds'), ('downloads', 'Downloads'), ('changelog', 'Changes'), ('support', 'Support')]
MEDIA = R + '/NexusExtension/src/media/art'; ART = json.load(open(R + '/Artwork/catalog.json', encoding='utf8'))
REEL = ['noodle-bar', 'hanami', 'galleon', 'event-horizon', 'hearth', 'mixtape']
# The worlds the front page can be: theme, the picture around the screen, its name here. Colours, corners and type are the themes' own.
WORLDS = [('nexus-light', 'cloud-sea', 'Nexus'), ('after-hours', 'rooftop', 'After Hours'), ('hanami', 'hanami', 'Hanami'), ('rainy-sill', 'rainy-sill', 'Rainy Sill'), ('sky-islands', 'sky-islands', 'Sky Islands'), ('northern-lake', 'northern-lake', 'Northern Lake')]
TYPE = {'display': ('Nexus Bricolage', 'bricolage-grotesque'), 'pixel': ('Nexus Pixelify', 'pixelify-sans'), 'tech': ('Nexus Grotesk', 'space-grotesk'), 'soft': ('Nexus Nunito', 'nunito'), 'story': ('Nexus Fraunces', 'fraunces')}
_t = json.load(open(R + '/Contracts/builtin-themes.json', encoding='utf8')); THEMES = {t['id']: t for t in (_t if isinstance(_t, list) else _t['themes'])}
def face(t): return f"'{TYPE[t['headingFont']][0]}',ui-sans-serif,system-ui,sans-serif"
def picker(): return ''.join(f'<input type="radio" name="world" id="w-{i}"{" checked" if not n else ""}><label for="w-{i}" class="w-{i}"><img src="images/art/{a}-still.avif" width="{SIZE[a][0]}" height="{SIZE[a][1]}" alt=""><span>{name}</span></label>' for n, (i, a, name) in enumerate(WORLDS))
def on(hexed):
    v = [int(hexed[i:i + 2], 16) / 255 for i in (1, 3, 5)]; l = sum(w * (x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4) for w, x in zip((.2126, .7152, .0722), v)); return '#fff' if 1.05 / (l + .05) >= (l + .05) / .05 else '#000'
def worlds_css():
    out = ''.join(f"@font-face{{font-family:'{n}';src:url(type/{f}.woff2) format('woff2');font-weight:{'400 500' if k == 'pixel' else '200 1000'};font-display:swap}}" for k, (n, f) in TYPE.items())
    for i, a, _ in WORLDS:
        t = THEMES[i]; c = t['colors']; dark = t['base'] == 'dark'
        out += f"\n{':root,' if i == WORLDS[0][0] else ''}body:has(#w-{i}:checked){{color-scheme:{t['base']};--bg:{c['bg']};--panel:{c['surface']};--ink:{c['text']};--soft:{c['textMuted']};--line:{c['border']};--accent:{c['accent']};--on:{on(c['accent'])};--link:{c.get('link') or c['accent']};--head:{face(t)};--hw:{t['headingWeight']};--r:{min(t['cardRadius'], 20)}px;--place:url(images/art/{a}-wide.avif);--shot:url(images/look-{i}.avif);--bio:{'#6cc79c' if dark else '#2f7d5b'};--eng:{'#f2809a' if dark else '#b3143c'};--alg:{'#a9a2ff' if dark else '#4b41c4'};--his:{'#eda05e' if dark else '#b4540a'};--art:{'#c4a1ff' if dark else '#7c3aed'}}}"
        out += f"\n.w-{i}{{font-family:{face(t)};font-weight:{min(t['headingWeight'], 700)}}}"
    return out + '\n'
NAMES = {a[0]: a[1] for a in ART['art']}
def moves(i, cls=''): return f'<picture><source media="(prefers-reduced-motion: reduce)" srcset="images/art/{i}-still.avif"><img src="images/art/{i}.avif" width="{SIZE[i][0]}" height="{SIZE[i][1]}" loading="lazy" alt="{html.escape(NAMES[i])}"></picture>'
def gallery():
    return ''.join(f'<h2>{html.escape(name)}</h2><ul class="tiles">' + ''.join(f'<li><a class="a-{a[0]}" href="images/art/{a[0]}.avif"><img src="images/art/{a[0]}-still.avif" width="{SIZE[a[0]][0]}" height="{SIZE[a[0]][1]}" loading="lazy" alt=""><span>{html.escape(a[1])}</span></a></li>' for a in ART['art'] if a[2] == c) + '</ul>' for c, name in ART['collections'])
def page(name):
    t = open(f'{W}/pages/{name}.html', encoding='utf8').read(); title, about = re.match(r'<!-- (.*?) \| (.*?) -->\n', t).groups(); body = t.split('-->\n', 1)[1].replace('REEL', ''.join(map(moves, REEL))).replace('PICKER', picker()).replace('COUNT', str(len(ART['art']))).replace('GALLERY', gallery() if name == 'looks' else '')
    menu = ''.join(f'<a href="{n}.html"{" aria-current=page" if n == name else ""}>{x}</a>' for n, x in NAV)
    return f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self'; style-src 'self'; font-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="referrer" content="no-referrer"><title>{html.escape(title)}</title><meta name="description" content="{html.escape(about)}">
<link rel="icon" href="images/icon.png"><link rel="stylesheet" href="style.css"></head>
<body><a class="skip" href="#main">Skip to the text</a>
<header class="wrap"><nav aria-label="Pages"><a class="name" href="index.html"><img src="images/icon.png" width="32" height="32" alt="">Nexus</a>{menu}</nav></header>
<main id="main">
{body}</main>
<footer class="wrap"><nav aria-label="More"><a href="privacy.html">Privacy</a><a href="support.html">Support</a><a href="downloads.html">Downloads</a><a href="changelog.html">Changes</a></nav>
<p>Nexus is an independent project. It is not affiliated with, endorsed by or sponsored by Schoology or PowerSchool.</p></footer></body></html>
'''
def size(path):
    """Width and height of an AVIF picture, from its largest 'ispe' box, so that building needs nothing beyond Python."""
    b = open(path, 'rb').read(); at = [m.start() for m in re.finditer(b'ispe', b[:65536])]
    return max((int.from_bytes(b[i + 8:i + 12], 'big'), int.from_bytes(b[i + 12:i + 16], 'big')) for i in at)
SIZE = {a[0]: size(f'{MEDIA}/{a[0]}-still.avif') for a in ART['art']}
class Look(HTMLParser):
    def __init__(s): super().__init__(); s.bad = []; s.ids = set(); s.links = []; s.h = []
    def handle_starttag(s, tag, a):
        a = dict(a)
        if 'id' in a: s.ids.add(a['id'])
        if re.fullmatch('h[1-6]', tag): s.h.append(int(tag[1]))
        if tag == 'img' and ('alt' not in a or 'width' not in a): s.bad.append('picture without alt or size: ' + a.get('src', ''))
        if tag == 'script' or any(k.startswith('on') for k in a) or 'style' in a: s.bad.append('script or style in <%s>' % tag)
        for k in ('src', 'href'):
            if k in a: s.links.append((tag, a[k]))
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); shutil.copytree(R + '/NexusExtension/src/media/type', OUT + '/type'); shutil.copytree(W + '/images', OUT + '/images'); os.makedirs(OUT + '/images/art')
for a in ART['art']:
    for s in ('', '-still'): shutil.copy(f'{MEDIA}/{a[0]}{s}.avif', OUT + '/images/art')
for _, i, _ in WORLDS: shutil.copy(f'{MEDIA}/{i}-wide.avif', OUT + '/images/art')
open(OUT + '/style.css', 'w', encoding='utf8').write(worlds_css() + open(W + '/style.css', encoding='utf8').read() + '\n@media (prefers-reduced-motion:no-preference){' + ''.join(f'.a-{a[0]}:is(:hover,:focus-visible)::before{{background-image:url(images/art/{a[0]}.avif)}}' for a in ART['art']) + '}\n')
seen = {}; bad = []; todo = []
for f in sorted(os.listdir(W + '/pages')):
    n = f[:-5]; t = page(n); open(f'{OUT}/{f}', 'w', encoding='utf8').write(t); l = Look(); l.feed(t); seen[f] = l
    bad += [f + ': ' + b for b in l.bad]; todo += [f + ': ' + re.sub('<.*?>', '', x) for x in re.findall(r'class="todo">(.*?)</span>', t)]
    if l.h.count(1) != 1 or any(b - a > 1 for a, b in zip(l.h, l.h[1:])): bad.append(f + ': headings out of order ' + str(l.h))
for f, l in seen.items():
    for tag, u in l.links:
        if u.startswith(('https://', 'mailto:')) and tag == 'a': continue
        p, _, frag = u.partition('#')
        if ':' in p or p.startswith('/') or (p and not os.path.exists(f'{OUT}/{p}')): bad.append(f'{f}: {tag} {u}')
        elif frag and frag not in seen[p or f].ids: bad.append(f'{f}: no place called {u}')
# What the store's policy says, the site says too.
policy = open(R + '/NexusExtension/store/privacy-policy.md', encoding='utf8').read(); site = open(OUT + '/privacy.html', encoding='utf8').read()
bad += ['privacy.html lacks "%s" of the store\'s policy' % h for h in re.findall(r'^## (.*)$', policy, re.M) if h not in site]
print('\n'.join('WRONG ' + b for b in bad)); print('Still the owner\'s: ' + ('; '.join(todo) or 'nothing')); print('%d pages in %s' % (len(seen), OUT))
sys.exit(1 if bad or todo and '--release' in sys.argv else 0)
