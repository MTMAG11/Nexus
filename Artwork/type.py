#!/usr/bin/env python3
"""The typefaces of the worlds at two fixed weights, for Windows and Android, which do not vary a typeface by themselves.
Read from Shared/Sources/NexusArt/Type (SIL Open Font License, see OFL.txt there); needs fontTools. python3 Artwork/type.py"""
import os
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = R + '/Artwork/type/font'; os.makedirs(OUT, exist_ok=True)
FACES = {'pixel': ('pixelify-sans', 400, 500), 'display': ('bricolage-grotesque', 400, 700), 'tech': ('space-grotesk', 400, 700), 'soft': ('nunito', 400, 700), 'story': ('fraunces', 400, 650)}
for key, (file, thin, bold) in FACES.items():
    for name, at, says in (('Regular', thin, 400), ('Bold', bold, 700)):
        f = instantiateVariableFont(TTFont(f'{R}/Shared/Sources/NexusArt/Type/{file}.ttf'), {'wght': at}); family = 'Nexus ' + key.title()
        f['name'].names = [n for n in f['name'].names if n.nameID in (0, 13, 14)]
        for i, v in ((1, family), (2, name), (3, f'{family} {name}'), (4, f'{family} {name}'), (6, f'Nexus{key.title()}-{name}')): f['name'].setName(v, i, 3, 1, 0x409); f['name'].setName(v, i, 1, 0, 0)
        f['OS/2'].usWeightClass = says; b = name == 'Bold'; f['OS/2'].fsSelection = f['OS/2'].fsSelection & ~0x61 | (0x20 if b else 0x40); f['head'].macStyle = 1 if b else 0
        if 'STAT' in f: del f['STAT']
        f.save(f'{OUT}/nexus_{key}{"_bold" if b else ""}.ttf')
