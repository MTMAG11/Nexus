#!/usr/bin/env python3
"""Themes made for the artwork. Every row is chosen by hand; what follows from it (borders, quiet text, how strongly the picture may show
behind text) is worked out here, so text stays readable on every one of them.

  python3 -I Artwork/presets.py    writes NexusExtension/src/core/art-themes.js; then run the extension's look test and scripts/gen-builtin-themes.py"""
import json, os
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); EXT = os.path.join(os.path.dirname(HERE), 'NexusExtension')
# id (its artwork), name, base, ground, panel, accent, sidebar, sidebar text, text, the rest of its character
ROWS = [
 ('neon-alley', 'Neon Alley', 'dark', '#160a16', '#24111f', '#ff6db6', '#10060f', '#ffd3e8', '#ffeaf4', dict(skin='glass', font='grotesk', headingFont='tech', radius=4, cardRadius=6, surfaceAlpha=.8, blur=10, tracking=.01)),
 ('data-core', 'Mainframe', 'dark', '#06111c', '#0c1d2c', '#54cfff', '#040c14', '#b9dcf2', '#dff2ff', dict(skin='terminal', font='mono', headingFont='mono', radius=0, cardRadius=0, density='compact', fontScale=.95, headingWeight=600, contentWidth=1240, texture='grid')),
 ('wet-glass', 'Night Bus', 'dark', '#1a1226', '#271b38', '#c9a5ff', '#120c1b', '#ddd0f2', '#f3ecff', dict(skin='glass', font='soft', headingFont='soft', radius=12, cardRadius=20, surfaceAlpha=.75, blur=14, borderWidth=0, shadow=1)),
 ('signal-tower', 'Signal', 'dark', '#04191b', '#0a282a', '#2fe3c3', '#021012', '#b5e3dc', '#e2fbf6', dict(skin='midnight', font='grotesk', headingFont='tech', radius=2, cardRadius=4, headingWeight=500, tracking=.02)),
 ('sky-islands', 'Sky Islands', 'light', '#f3e3ec', '#fff8fb', '#6a3fb5', '#46458c', '#f3ecff', '#2a1f3d', dict(skin='retro', font='soft', headingFont='pixel', radius=0, cardRadius=0, borderWidth=2, shadow=2, headingWeight=600)),
 ('crystal-cave', 'Crystal Cave', 'dark', '#0d0d24', '#181838', '#7fd6ff', '#08081a', '#c6cdf5', '#e8edff', dict(skin='blueprint', font='mono', headingFont='pixel', radius=0, cardRadius=0, borderWidth=2, headingWeight=700)),
 ('side-scroller', 'Hill Run', 'light', '#d9f1fb', '#ffffff', '#187a3d', '#1f5aa6', '#ffffff', '#14202b', dict(skin='brutalist', font='soft', headingFont='pixel', radius=0, cardRadius=0, borderWidth=3, shadow=3, headingWeight=700)),
 ('dungeon', 'Dungeon', 'dark', '#1c1626', '#2a2136', '#ffb454', '#130e1b', '#e0d3c4', '#f6ece0', dict(skin='retro', font='humanist', headingFont='pixel', radius=0, cardRadius=0, borderWidth=2, shadow=2, headingWeight=600)),
 ('event-horizon', 'Event Horizon', 'dark', '#0b0710', '#17101c', '#ffb27a', '#060409', '#e6d3cc', '#fbf1ea', dict(skin='minimal', font='grotesk', headingFont='tech', radius=2, cardRadius=0, headingWeight=500, tracking=-.01, contentWidth=1080)),
 ('ringed-giant', 'Ringed Giant', 'dark', '#130f2e', '#201b47', '#ffcf8a', '#0c0a20', '#d6cff5', '#f1edff', dict(skin='glass', font='system', headingFont='display', radius=14, cardRadius=22, surfaceAlpha=.8, blur=12, shadow=1)),
 ('ice-moon', 'Ice Moon', 'dark', '#0e1a2e', '#182740', '#a9d5ff', '#091222', '#c8d8ec', '#eaf3ff', dict(skin='midnight', font='system', headingFont='system', radius=10, cardRadius=14, headingWeight=500, tracking=-.01)),
 ('star-nursery', 'Star Nursery', 'dark', '#131c2b', '#1f2a3c', '#ffb9a6', '#0b121d', '#dcd6da', '#fdf0ec', dict(skin='paper', font='humanist', headingFont='story', radius=6, cardRadius=10, headingWeight=600, texture='grain', fontScale=1.05)),
 ('understory', 'Understory', 'light', '#edf2dd', '#fbfdf3', '#3d6b1f', '#24361a', '#e4efcf', '#1d2812', dict(skin='classic', font='humanist', headingFont='story', radius=10, cardRadius=14, headingWeight=600)),
 ('hanami', 'Hanami', 'light', '#eaf3fa', '#ffffff', '#ad3868', '#f8dbe6', '#4d1f33', '#2b2230', dict(skin='pastel', font='soft', headingFont='soft', radius=14, cardRadius=20, borderWidth=0, density='spacious', navActive='#ffffff')),
 ('dahlia', 'Dahlia', 'dark', '#180a1c', '#271229', '#ff9f80', '#100613', '#f0cfd2', '#fdeae6', dict(skin='classic', font='humanist', headingFont='story', radius=20, cardRadius=28, shadow=1, headingWeight=600)),
 ('meadow', 'Poppy Field', 'light', '#f4f2e2', '#fffef7', '#b3341f', '#4d5423', '#f6f3dc', '#2a2816', dict(skin='paper', font='serif', headingFont='story', radius=3, cardRadius=2, headingWeight=600, fontScale=1.05, texture='ruled')),
 ('chrome', 'Chrome', 'light', '#f0dcea', '#fff6fb', '#8a2f86', '#5b3470', '#ffe6f7', '#2c1530', dict(skin='y2k', font='geneva', headingFont='tech', radius=14, cardRadius=16, shadow=2, tracking=.01)),
 ('vector-hills', 'Vector', 'dark', '#03100a', '#071b10', '#5dffa0', '#020a06', '#a5e8bf', '#d8ffe6', dict(skin='blueprint', font='mono', headingFont='tech', radius=0, cardRadius=0, headingWeight=500, tracking=.03, density='compact', texture='grid')),
 ('desktop-95', 'Beige Box', 'light', '#c3c7cb', '#dfe1e4', '#000080', '#b8bcc1', '#111111', '#0d0d0d', dict(skin='retro', font='geneva', headingFont='geneva', radius=0, cardRadius=0, borderWidth=2, shadow=2, density='compact')),
 ('mixtape', 'Mixtape', 'light', '#f7e7cf', '#fffaf0', '#b8421a', '#4a2318', '#ffe5c4', '#33190f', dict(skin='classic', font='humanist', headingFont='display', radius=16, cardRadius=24, borderWidth=2, headingWeight=800, texture='stripes')),
 ('rainy-sill', 'Rainy Sill', 'dark', '#1b1a24', '#2a2733', '#ffc47e', '#121119', '#dcd5d8', '#f8efe6', dict(skin='classic', font='soft', headingFont='story', radius=12, cardRadius=18, borderWidth=0, shadow=1, headingWeight=500)),
 ('hearth', 'Hearth', 'dark', '#1d0f0a', '#2e1a12', '#ffa05c', '#130906', '#f0cfb6', '#fdeadb', dict(skin='paper', font='serif', headingFont='story', radius=5, cardRadius=8, fontScale=1.05, texture='grain', headingWeight=600)),
 ('knit', 'Winter Knit', 'light', '#fbeeea', '#fffaf8', '#a5202f', '#771824', '#ffe6e2', '#33131a', dict(skin='pastel', font='soft', headingFont='story', radius=10, cardRadius=16, borderWidth=1, density='spacious', headingWeight=600)),
 ('lanterns', 'Lantern Festival', 'dark', '#0f1428', '#1a2140', '#ffbf66', '#0a0d1c', '#e5d8c8', '#fbf1e2', dict(skin='midnight', font='humanist', headingFont='story', radius=8, cardRadius=12, headingWeight=600, fontScale=1.05)),
 ('cloud-sea', 'Above the Clouds', 'light', '#fdeee4', '#fffaf6', '#b0461e', '#6a384e', '#ffe9dc', '#3a1f22', dict(skin='glass', font='soft', headingFont='story', radius=14, cardRadius=20, surfaceAlpha=.8, blur=12, borderWidth=0, shadow=1, headingWeight=500)),
 ('ridgelines', 'Ridgelines', 'light', '#e6edf2', '#f8fbfd', '#2b5b7c', '#26404f', '#dfecf3', '#16242d', dict(skin='minimal', font='grotesk', headingFont='tech', radius=2, cardRadius=2, headingWeight=600, contentWidth=1060)),
 ('northern-lake', 'Northern Lake', 'dark', '#061820', '#0d2631', '#6dffb8', '#031017', '#bfe6dd', '#e4fbf5', dict(skin='glass', font='system', headingFont='tech', radius=10, cardRadius=18, surfaceAlpha=.75, blur=14, headingWeight=600)),
 ('last-dune', 'Last Dune', 'light', '#f8e6d4', '#fff8f0', '#a2451a', '#3d2340', '#ffe2c9', '#36190f', dict(skin='classic', font='humanist', headingFont='story', radius=8, cardRadius=8, headingWeight=600, tracking=.005)),
 ('cut-paper', 'Cut Paper', 'light', '#fbeee0', '#fffaf3', '#b1421d', '#56285b', '#ffe6d6', '#321a30', dict(skin='classic', font='grotesk', headingFont='display', radius=8, cardRadius=12, borderWidth=0, shadow=3, headingWeight=800)),
 ('arcade', 'Arcade', 'light', '#fbe9e6', '#ffffff', '#2a5698', '#f4cdc6', '#4a1f24', '#222b45', dict(skin='minimal', font='geometric', headingFont='geometric', radius=0, cardRadius=0, headingWeight=500, tracking=.02, navActive='#fff6f4')),
 ('silk', 'Silk', 'light', '#f1ecf9', '#fdfbff', '#6846ad', '#e2d8f3', '#33244f', '#281e3c', dict(skin='pastel', font='humanist', headingFont='story', radius=18, cardRadius=28, borderWidth=0, density='spacious', headingWeight=400, navActive='#fdfbff')),
 ('zen-garden', 'Zen Garden', 'light', '#f2ede3', '#fbf8f1', '#56653a', '#e6dfd0', '#37352a', '#2b2a22', dict(skin='minimal', font='editorial', headingFont='editorial', radius=2, cardRadius=0, density='spacious', headingWeight=500, contentWidth=1000, navActive='#fbf8f1')),
]
rgb = lambda h: [int(h[i:i + 2], 16) for i in (1, 3, 5)]
hexed = lambda c: '#%02x%02x%02x' % tuple(max(0, min(255, round(v))) for v in c)
mix = lambda a, b, t: [x + (y - x) * t for x, y in zip(a, b)]
def lum(c): v = [(x / 255) / 12.92 if x / 255 <= .03928 else ((x / 255 + .055) / 1.055) ** 2.4 for x in c]; return .2126 * v[0] + .7152 * v[1] + .0722 * v[2]
def ratio(a, b): x, y = sorted((lum(a), lum(b)), reverse=True); return (x + .05) / (y + .05)
def until(color, toward, grounds, need):      # moves a colour toward the text only as far as it takes to be read
    t = 0
    while t < 1 and min(ratio(mix(color, toward, t), g) for g in grounds) < need: t += .02
    return mix(color, toward, t)
def main():
    out = []
    for i, name, base, bg, surface, accent, side, sideText, text, more in ROWS:
        B, S, T = rgb(bg), rgb(surface), rgb(text); more = dict(more); nav = more.pop('navActive', None)
        img = Image.open(os.path.join(EXT, 'src/media/art', i + '-wide.avif')).convert('RGB').resize((64, 40), Image.BOX); px = sorted((img.getpixel((x, y)) for x in range(64) for y in range(40)), key=lum)
        worst = px[int(len(px) * (.96 if base == 'dark' else .04))]
        muted = until(mix(T, S, .3), T, [B, S], 5.2); opacity = .85
        ok = lambda o: ratio(T, mix(B, worst, o)) >= 6 and ratio(muted, mix(B, worst, o)) >= 4
        while opacity > .1 and not ok(opacity): opacity -= .05
        signs = dict(positive='#4cc38a', warning='#e0a43c', danger='#ff7f75') if base == 'dark' else dict(positive='#146c47', warning='#8f5300', danger='#b42f26')
        s2 = mix(S, T, .08); grounds = [B, S, s2]
        c = dict(accent=hexed(until(rgb(accent), T, [B, S], 4.5)), bg=bg, surface=surface, surface2=hexed(s2), text=text, textMuted=hexed(until(muted, T, [s2], 4.5)), border=hexed(mix(S, T, .6 if more.get('borderWidth', 1) > 1 else .17)),
                 sidebar=side, sidebarText=sideText, **{k: hexed(until(rgb(v), T, grounds, 4.5)) for k, v in signs.items()})
        if nav: c['navActive'] = nav
        out.append([i, name, base, c, dict(more, background=dict(enabled=False, kind='library', media='art-' + i, opacity=round(opacity, 2)))])
        print(f'{i:15} {name:18} picture at {opacity:.2f}  text {ratio(T, S):.1f}  accent {c["accent"]}')
    js = '// Made by Artwork/presets.py. Change that, not this.\n(function (root) {\n  root.NexusArtThemes = [\n%s,\n  ];\n})(globalThis);\n' % ',\n'.join('    ' + json.dumps(r, ensure_ascii=False) for r in out)
    open(os.path.join(EXT, 'src/core/art-themes.js'), 'w', encoding='utf-8').write(js)
main()
