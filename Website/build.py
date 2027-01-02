#!/usr/bin/env python3
"""Puts the website together: python3 -I Website/build.py [--release] [--service=http://localhost:8787]. Nothing is uploaded.
pages/*.html are the texts; every page gets the same head, menu and foot. The result is in Website/site/ (not in Git). To look at it: python3 -m http.server 8090 --bind 127.0.0.1 -d Website/site
site.json has the addresses. The page for feedback needs only `feedback`; without a service the others that need one are not made, and what the texts say about it follows (<!--service--> … <!--without--> … <!--end-->).
--release refuses while anything is still marked as the owner's to fill in."""
import html, json, os, re, shutil, sys
from html.parser import HTMLParser
W = os.path.dirname(os.path.abspath(__file__)); OUT = W + '/site'; R = os.path.dirname(W)
SITE = json.load(open(W + '/site.json', encoding='utf8')); SITE.update(a[2:].split('=', 1) for a in sys.argv[1:] if re.match('--(service|feedback|address|turnstile|store)=', a)); SERVICE = SITE['service'].rstrip('/'); FEEDBACK = SERVICE or SITE['feedback'].rstrip('/')
if any(u and not re.fullmatch(r'(https://[a-z0-9.-]+|http://(localhost|127\.0\.0\.1):\d+)(/~?[A-Za-z0-9_/-]+)?', u) for u in (SERVICE, FEEDBACK)) or SITE['address'] and not re.fullmatch(r'https://[a-z0-9.-]+', SITE['address']) or '--release' in sys.argv and FEEDBACK.startswith('http:'): sys.exit('site.json: an address is not usable')
BEACON = 'https://static.cloudflareinsights.com/beacon.min.js'  # counts visits: no cookies, nobody recognized again
LIVE = ['beta', 'community', 'feedback', 'status']; FIRST = ['beta', 'feedback']  # need the service (FIRST: only the part that is open now), and a script of ours to ask it
NAV = [('demo', 'Try it'), ('themes', 'Themes'), *([('community', 'Community')] if SERVICE else []), ('downloads', 'Get Nexus'), ('support', 'Support')]
FOOT = [('looks', 'Pictures'), ('changelog', 'Changes'), ('install', 'Install and update'), *([('beta', 'Beta Program')] if FEEDBACK else []), ('privacy', 'Privacy'), *([('feedback', 'Feedback')] if FEEDBACK else []), *([('status', 'Service status')] if SERVICE else [])]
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
# The families of course pictures and which theme wears which, as the extension has them.
_w = open(R + '/NexusExtension/src/core/worlds.js', encoding='utf8').read()
FAMILY = {k: re.findall(r"'([\w-]+)'", v) for k, v in re.findall(r"(\w+): \{ name: '[^']*', art: \[([^\]]*)\]", _w)}; WEARS = {i: k for k, v in re.findall(r"(\w+): '([a-z0-9 -]+)'", _w[_w.index('const WEARS'):_w.index('const OF')]) for i in v.split()}
def mini(cls): return f'<span class="mini {cls}" aria-hidden="true"><i></i><b></b><b></b><b></b><b></b></span>'
def shown():
    """Picture themes first, one of each family in turn; the plain ones follow."""
    rows = {k: [t for t in THEMES.values() if t.get('covers', WEARS.get(t['id'])) == k] for k in FAMILY}; return [l[n] for n in range(max(map(len, rows.values()))) for l in rows.values() if n < len(l)]
def themes(): return '<ul class="tiles looks">' + ''.join(f'<li><a href="demo/index.html?theme={t["id"]}">{mini("t-" + t["id"])}<span>{html.escape(t["name"])}</span></a></li>' for t in shown()) + '</ul>'
def themes_css():
    out = ''
    for t in shown():
        c = t['colors']; l = FAMILY[t.get('covers', WEARS.get(t['id']))]; l = sorted(l, key=lambda x: x != t['id'])
        out += f"\n.t-{t['id']}{{--b:{c['bg']};--s:{c.get('sidebar') or c['surface']};--k:{c['surface']};--l:{c['border']};--a:{c['accent']};--x:{c['text']}}}" + ''.join(f".t-{t['id']} b:nth-of-type({n + 1}){{background-image:url(images/art/{l[n]}-still.avif)}}" for n in range(4))
    return out + ''.join(f"\n.f-{k} b:nth-of-type({n + 1}){{background-image:url(images/art/{l[n]}-still.avif)}}" for k, l in FAMILY.items() for n in range(4)) + '\n'
def policy_html():
    """The store's privacy policy (NexusExtension/store/privacy-policy.md) as it stands, so that the site cannot say anything else."""
    out, items = [], False; text = open(R + '/NexusExtension/store/privacy-policy.md', encoding='utf8').read()
    rich = lambda s: re.sub(r'\[([^\]]+)\](?!\()', r'<span class="todo">[\1]</span>', re.sub(r'\[([^\]]+)\]\((mailto:[^)]+)\)', r'<a href="\2">\1</a>', re.sub(r'\*\*(.+?)\*\*', r'<b>\1</b>', html.escape(s, quote=False).replace("'", '’'))))
    for b in (x.strip() for x in text.split('\n')):
        if not b or b.startswith(('# ', '*For the owner')): continue
        if b.startswith('- ') != items: out.append('</ul>' if items else '<ul>'); items = not items
        out.append(f'<li>{rich(b[2:])}</li>' if items else f'<h2>{rich(b[3:])}</h2>' if b.startswith('## ') else f'<p>{rich(b)}</p>')
    return '\n'.join(out)
STORE = SITE['store']
if STORE and not re.fullmatch(r'https://chromewebstore\.google\.com/detail/[a-z0-9-]+/[a-p]{32}', STORE): sys.exit('store: the address of the listing')
# Arrows drawn by hand, as lines, so that they can draw themselves when they come into view (style.css). They only point; nothing is said by them alone.
ARROWS = {'left': ('0 0 120 60', 'M114 12C92 2 66 6 58 22s18 22 16 6S38 14 12 40', 'M30 38 12 40l4-18'), 'down': ('0 0 70 90', 'M12 6c34-2 48 14 38 28S18 40 24 26s34 10 20 54', 'M30 66l14 14 12-16'), 'next': ('0 0 90 40', 'M4 26C26 6 52 6 82 20', 'M66 10l16 10-14 14')}
def arrow(n): box, line, head = ARROWS[n]; return f'<svg class="arrow {n}" viewBox="{box}" aria-hidden="true" focusable="false"><path pathLength="1" d="{line}"/><path pathLength="1" d="{head}"/></svg>'
def either(t, word, on): return re.sub(r'<!--%s-->((?:(?!<!--).)*)(?:<!--without-->((?:(?!<!--).)*))?<!--end-->' % word, lambda m: m.group(1) if on else m.group(2) or '', t, flags=re.S)
def chosen(t): return serviced(either(either(t, 'store', STORE), 'feedback', FEEDBACK).replace('"STORE"', f'"{STORE}"').replace('\nPOLICY\n', '\n' + policy_html() + '\n'))
def serviced(t): return re.sub(r'<!--service-->(.*?)(?:<!--without-->(.*?))?<!--end-->', lambda m: m.group(1) if SERVICE else m.group(2) or '', t, flags=re.S)
HIDDEN = ['404']
def url(name): return SITE['address'] + '/' + ('' if name == 'index' else name)      # without .html: the host sends the other form on to this one
def found(name, title, about, body):
    """What search engines and link previews read. Only what the page itself says: no ratings, no numbers of users."""
    t, d, pic = html.escape(title), html.escape(about), SITE['address'] + '/images/social.jpg'; plain = lambda s: html.unescape(re.sub(r'\s+', ' ', re.sub('<.*?>', '', s))).strip()
    graph = [{'@type': 'WebPage', '@id': url(name), 'url': url(name), 'name': title, 'description': about, 'inLanguage': 'en', 'isPartOf': {'@id': url('index') + '#site'}}]
    if name == 'index': graph += [{'@type': 'WebSite', '@id': url('index') + '#site', 'url': url('index'), 'name': 'Nexus for School', 'alternateName': 'Nexus', 'inLanguage': 'en'},
        {'@type': 'SoftwareApplication', '@id': url('index') + '#app', 'name': 'Nexus for School', 'url': url('index'), 'description': about, 'applicationCategory': 'EducationalApplication', 'operatingSystem': 'Chrome', 'image': pic, 'offers': {'@type': 'Offer', 'price': '0', 'priceCurrency': 'USD'}, **({'installUrl': STORE} if STORE else {})}]
    asked = re.findall(r'<details><summary>(.*?)</summary><p>(.*?)</p></details>', body, re.S)
    if asked: graph.append({'@type': 'FAQPage', '@id': url(name) + '#questions', 'mainEntity': [{'@type': 'Question', 'name': plain(q), 'acceptedAnswer': {'@type': 'Answer', 'text': plain(a)}} for q, a in asked]})
    data = json.dumps({'@context': 'https://schema.org', '@graph': graph}, ensure_ascii=False).replace('<', '\\u003c')
    return (f'<link rel="canonical" href="{url(name)}"><meta property="og:type" content="website"><meta property="og:site_name" content="Nexus for School"><meta property="og:url" content="{url(name)}"><meta property="og:title" content="{t}"><meta property="og:description" content="{d}">'
        f'<meta property="og:image" content="{pic}"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta property="og:image:alt" content="The Nexus home page with classes, homework and progress"><meta name="twitter:card" content="summary_large_image"><script type="application/ld+json">{data}</script>')
def page(name):
    t = chosen(open(f'{W}/pages/{name}.html', encoding='utf8').read()); title, about = re.match(r'<!-- (.*?) \| (.*?) -->\n', t).groups(); body = t.split('-->\n', 1)[1].replace('REEL', ''.join(map(moves, REEL))).replace('PICKER', picker()).replace('COUNT', str(len(ART['art']))).replace('GALLERY', gallery() if name == 'looks' else '').replace('THEMES', themes() if name == 'themes' else '')
    body = re.sub('ARROW-([a-z]+)', lambda m: arrow(m.group(1)), body)
    menu = ''.join(f'<a href="{n}.html"{" aria-current=page" if n == name else ""}>{x}</a>' for n, x in NAV); live = name in LIVE; count = SITE['count'] if '--release' in sys.argv and not live else ''; at = FEEDBACK if name in FIRST else SERVICE; origin = '/'.join(at.split('/')[:3]); person = 'https://challenges.cloudflare.com' if name == 'feedback' and SITE['turnstile'] else ''
    foot = ''.join(f'<a href="{n}.html">{x}</a>' for n, x in FOOT); policy = "default-src 'none'; img-src 'self'" + (" blob:; script-src 'self' " + person + '; connect-src ' + origin if live else f'; script-src {BEACON}; connect-src https://cloudflareinsights.com' if count else '') + ("; frame-src 'self'" if name == 'demo' else '; frame-src ' + person if person else '') + "; style-src 'self'; font-src 'self'; base-uri 'none'; form-action 'none'"
    head = ('<meta name="robots" content="noindex">' if name in HIDDEN else found(name, title, about, body) if SITE['address'] else '') + (f'<meta name="nexus-service" content="{at}"><script src="live.js" defer></script>' if live else '') + (f'<script src="{person}/turnstile/v0/api.js" defer></script>' if person else '')
    return f'''<!doctype html>
<html lang="en"{f' data-person="{SITE["turnstile"]}"' if person else ""}><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="{policy}">
<meta name="referrer" content="same-origin"><title>{html.escape(title)}</title><meta name="description" content="{html.escape(about)}">
<link rel="icon" href="images/icon.png"><link rel="stylesheet" href="style.css">{head}</head>
<body><a class="skip" href="#main">Skip to the text</a>
<header class="wrap"><nav aria-label="Pages"><a class="name" href="index.html"><img src="images/icon.png" width="32" height="32" alt="">Nexus</a>{menu}</nav></header>
<main id="main">
{body}</main>
<footer class="wrap"><nav aria-label="More">{foot}</nav>
<p>Nexus is an independent project. It is not affiliated with, endorsed by or sponsored by Schoology or PowerSchool, whose names are trademarks of their owners.</p></footer>{f'''<script type="module" src="{BEACON}" data-cf-beacon='{{"token":"{count}"}}'></script>''' if count else ''}</body></html>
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
        if tag == 'script' and a.get('type') != 'application/ld+json' and a.get('src') not in ('live.js', BEACON, 'https://challenges.cloudflare.com/turnstile/v0/api.js') or any(k.startswith('on') for k in a) or 'style' in a: s.bad.append('script or style in <%s>' % tag)
        for k in ('src', 'href'):
            if k in a: s.links.append((tag, a[k]))
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); shutil.copytree(R + '/NexusExtension/src/media/type', OUT + '/type'); shutil.copytree(W + '/images', OUT + '/images'); os.makedirs(OUT + '/images/art')
for a in ART['art']:
    for s in ('', '-still'): shutil.copy(f'{MEDIA}/{a[0]}{s}.avif', OUT + '/images/art')
for _, i, _ in WORLDS: shutil.copy(f'{MEDIA}/{i}-wide.avif', OUT + '/images/art')
open(OUT + '/style.css', 'w', encoding='utf8').write(worlds_css() + themes_css() + open(W + '/style.css', encoding='utf8').read() + '\n@media (prefers-reduced-motion:no-preference){' + ''.join(f'.a-{a[0]}:is(:hover,:focus-visible)::before{{background-image:url(images/art/{a[0]}.avif)}}' for a in ART['art']) + '}\n')
# The demo is the extension itself: its screens, its background in a worker, and an invented student (demo/). Only what it needs is copied.
def demo():
    E = R + '/NexusExtension'; D = OUT + '/demo'; os.makedirs(D)
    for d in ('core', 'ui', 'media'): shutil.copytree(f'{E}/src/{d}', f'{D}/src/{d}')
    for f in ('background.js', 'cloud.js', 'guard.js', 'shared.js'): shutil.copy(f'{E}/src/{f}', D + '/src')
    shutil.copy(E + '/src/app/app.js', D + '/src'); shutil.copy(W + '/demo/worker.js', D + '/src/demo-worker.js')
    for f in ('clock.js', 'chrome-page.js', 'student.js', 'demo.css'): shutil.copy(f'{W}/demo/{f}', D)
    u = D + '/src/core/util.js'; t = open(u, encoding='utf8').read(); assert '  const STORE = false;' in t; open(u, 'w', encoding='utf8').write(t.replace('  const STORE = false;', '  const STORE = true;'))      # what a visitor tries is what the store has
    app = open(E + '/src/app/app.html', encoding='utf8').read(); scripts = re.findall(r'<script src="([^"]+)"></script>', app); version = json.load(open(E + '/manifest.json'))['version']
    src = ['clock.js', 'chrome-page.js'] + ['src/' + (x[3:] if x.startswith('../') else x) for x in scripts]
    open(D + '/index.html', 'w', encoding='utf8').write(f"""<!doctype html>
<html lang="en" data-version="{version}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Nexus, with an invented student</title><meta name="robots" content="noindex"><link rel="icon" href="../images/icon.png">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; worker-src 'self'; connect-src 'self'; img-src 'self' data: blob:; media-src 'self' blob:; style-src 'self' 'unsafe-inline'; font-src 'self' data: blob:; base-uri 'none'; form-action 'none'">
<link rel="stylesheet" href="demo.css"></head><body><div id="root"></div>{''.join(f'<script src="{x}"></script>' for x in src)}</body></html>
"""); needs = ['src/' + x for l in re.findall(r'^importScripts\((.*)\)', open(D + '/src/background.js', encoding='utf8').read(), re.M) for x in re.findall(r"'([^']+)'", l)]; return [x for x in src + needs if not os.path.exists(f'{D}/{x}')]
missing = demo()
seen = {}; bad = ['demo lacks ' + x for x in missing]; todo = [] if SITE['turnstile'] or not FEEDBACK else ['site.json: turnstile, the public key of the check on the feedback form (docs/launch.md). Without it the service takes nothing from the website']
if FEEDBACK: shutil.copy(W + '/live.js', OUT)
for f in sorted(os.listdir(W + '/pages')):
    if f[:-5] in LIVE and not (FEEDBACK if f[:-5] in FIRST else SERVICE): continue
    n = f[:-5]; t = page(n); open(f'{OUT}/{f}', 'w', encoding='utf8').write(t); l = Look(); l.feed(t); seen[f] = l
    bad += [f + ': ' + b for b in l.bad]; todo += [f + ': ' + re.sub('<.*?>', '', x) for x in re.findall(r'class="todo">(.*?)</span>', t)]
    if l.h.count(1) != 1 or any(b - a > 1 for a, b in zip(l.h, l.h[1:])): bad.append(f + ': headings out of order ' + str(l.h))
for f, l in seen.items():
    for tag, u in l.links:
        if u.startswith(('https://', 'mailto:')) and tag in ('a', 'script') or tag == 'link' and SITE['address'] and u.startswith(SITE['address'] + '/'): continue
        p, _, frag = u.partition('#'); p = p.split('?')[0]
        if ':' in p or p.startswith('/') or (p and not os.path.exists(f'{OUT}/{p}')): bad.append(f'{f}: {tag} {u}')
        elif frag and (p or f) in seen and frag not in seen[p or f].ids: bad.append(f'{f}: no place called {u}')
# The host shows this one at whatever address was not found, also deeper ones, so its own links start at the top.
t = open(OUT + '/404.html', encoding='utf8').read(); open(OUT + '/404.html', 'w', encoding='utf8').write(re.sub(r'(href|src)="(?![a-z]+:|#|/)', r'\1="/', t))
# The host sends an .html address on to the one without, and a browser remembers that step for good, with the rules it had then. So the pages point at the last address at once: one step less, and a click inside the site is known to come from inside it.
if SITE['address'] and '--release' in sys.argv:
    for f in seen:
        t = open(f'{OUT}/{f}', encoding='utf8').read(); open(f'{OUT}/{f}', 'w', encoding='utf8').write(re.sub(r'(<a\b[^>]*?href=")(/?)([a-z0-9-]+)\.html(?=["#?])', lambda m: m[1] + (m[2] + m[3] if m[3] != 'index' else '/'), t))
# root/ goes to the top of the site as it is, byte for byte (Google's proof that the site is the owner's). The host would send an .html address on to the one without; the rule answers it directly.
import subprocess
own = sorted(os.listdir(W + '/root'))
for f in own: shutil.copy(f'{W}/root/{f}', OUT)
open(OUT + '/_redirects', 'w', encoding='utf8').write(''.join(f'/{f} /{f[:-5]} 200\n' for f in own if f.endswith('.html')))
if SITE['address']:
    def day(n): return subprocess.run(['git', '-C', W, 'log', '-1', '--format=%cs', '--', f'pages/{n}.html'], capture_output=True, text=True).stdout.strip()
    open(OUT + '/sitemap.xml', 'w', encoding='utf8').write('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' + ''.join(f'<url><loc>{url(n)}</loc>' + (f'<lastmod>{day(n)}</lastmod>' if day(n) else '') + '</url>\n' for n in sorted((f[:-5] for f in seen if f[:-5] not in HIDDEN), key=lambda n: (n != 'index', n))) + '</urlset>\n')
    open(OUT + '/robots.txt', 'w', encoding='utf8').write(f'User-agent: *\nAllow: /\n\nSitemap: {SITE["address"]}/sitemap.xml\n')
files = [os.path.join(d, f) for d, _, fs in os.walk(OUT) for f in fs]      # what may be dropped into Cloudflare Pages by hand: 1,000 files of 25 MiB each
if len(files) > 990: bad.append('%d files are too many to upload by hand' % len(files))
bad += ['too large: ' + f for f in files if os.path.getsize(f) > 25 * 2 ** 20]
# What the host sends with every page: nobody may frame the site but the site, and pictures may be kept for a week.
open(OUT + '/_headers', 'w', encoding='utf8').write('''/*
  X-Content-Type-Options: nosniff
  X-Frame-Options: SAMEORIGIN
  Referrer-Policy: same-origin
  Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(), usb=()
  Cross-Origin-Opener-Policy: same-origin
/images/*
  Cache-Control: public, max-age=604800
/type/*
  Cache-Control: public, max-age=604800
/demo/src/media/*
  Cache-Control: public, max-age=604800
''')
print('\n'.join('WRONG ' + b for b in bad)); print('Still the owner\'s: ' + ('; '.join(todo) or 'nothing')); print('%d pages in %s' % (len(seen), OUT))
sys.exit(1 if bad or todo and '--release' in sys.argv else 0)
