#!/usr/bin/env python3
"""Makes the Safari version of Nexus Extension in Enhanced/Built, from NexusExtension as it is. Run by project.sh.
LAB=1: also runs on the invented school of lab/server.py on this Mac. Such a build says so in its name and is only for tests."""
import json, os, re, shutil
here = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); src = os.path.join(here, '..', 'NexusExtension'); out = os.path.join(here, 'Enhanced', 'Built'); lab = os.environ.get('LAB') == '1'
shutil.rmtree(out, ignore_errors=True); os.makedirs(out)
for d in ('src', 'icons'): shutil.copytree(os.path.join(src, d), os.path.join(out, d))
for f in ('shim.js', 'phone.js', 'phone-link.js'): shutil.copy(os.path.join(here, 'Enhanced', 'Safari', f), os.path.join(out, 'src', f))
os.remove(os.path.join(out, 'src', 'offscreen.html'))
m = json.load(open(os.path.join(src, 'manifest.json')))
for k in ('key', 'minimum_chrome_version', 'optional_permissions'): m.pop(k)          # no notices from Safari on a phone
m['permissions'] = [p for p in m['permissions'] if p != 'offscreen'] + ['nativeMessaging']      # to Nexus on the same phone
worker = open(os.path.join(src, 'src', 'background.js')).read(); imports = re.findall(r"'([^']+)'", re.search(r'^importScripts\((.*)\);$', worker, re.M).group(1))
# What the worker loads after itself comes after it here too: left out, whatever asks for it fails.
last = re.findall(r"'([^']+)'", ' '.join(re.findall(r'^importScripts\((.*)\);$', worker, re.M)[1:]))
page = re.findall(r'src="([^"]+)"', open(os.path.join(src, 'src', 'offscreen.html')).read())
m['background'] = {'scripts': ['src/' + f for f in ['shim.js', *imports, *[f for f in page if f not in imports], 'background.js', *last, 'phone-link.js']], 'persistent': False}
m['content_scripts'][-1]['js'].append('src/phone.js')
# Safari on a phone shows the popup as wide as the phone. In Chrome its window takes the size of what is in it.
p = os.path.join(out, 'src', 'popup.html'); s = open(p).read(); old = 'html,body{margin:0}'; assert s.count(old) == 1, 'popup.html changed: look at this script'
open(p, 'w').write(s.replace(old, old + '#root{width:auto!important;min-width:340px;box-sizing:border-box}'))
# What a phone needs inside Nexus's own frames: room to touch, letters that iOS does not zoom at, and in the app no second way back.
p = os.path.join(out, 'src', 'app', 'frame.html'); s = open(p).read(); assert s.count('</style>') == 1, 'frame.html changed: look at this script'
open(p, 'w').write(s.replace('</style>', '.inapp.nx.nx .nx-visit{display:none}@media (max-width:760px){.nx.nx input,.nx.nx select,.nx.nx textarea{font-size:16px}.nx.nx .btn,.nx.nx .chip{min-height:40px}}</style>'))
# Safari ends a page whose frame reaches for a tab. The frame and the page's script both call the background page instead, which joins them (shim.js).
for name, x, y in [('app/frame.js', "c.tabs.connect(hello.tab, { frameId: 0, name: 'nexus-frame:' + id })", "c.runtime.connect({ name: 'nexus-frame:' + id })"),
                   ('page/page.js', "frames.set(r.id, f); el.src =", "frames.set(r.id, f); onLine(chrome.runtime.connect({ name: 'nexus-frame:' + r.id })); el.src ="),
                   ('page/page.js', "line.sender && line.sender.id === chrome.runtime.id && frames.get", "frames.get")]:
    p = os.path.join(out, 'src', name); s = open(p).read(); assert s.count(x) == 1, name + ' changed: look at this script'; open(p, 'w').write(s.replace(x, y))
# On a phone the other half is called Nexus, not Nexus Desk. The history of versions keeps its words.
for f in ('ui/views-settings.js', 'ui/views-calendar.js', 'ui/views-schedule.js', 'background.js'):
    p = os.path.join(out, 'src', f); lines = open(p).read().split('\n')
    for i, l in enumerate(lines):
        if not re.match(r"\s*\['1\.", l) and not l.lstrip().startswith(('//', '*', '/*')) and '*/' not in l:
            for a, b in (('Nexus Desk Mac app', 'Nexus app'), ('Nexus Desk app on this Mac', 'Nexus app on this phone'), ('app on this Mac', 'app on this phone'), ('app on this computer', 'app on this phone'), ('Nexus Desk', 'Nexus')): l = l.replace(a, b)
            lines[i] = l
    open(p, 'w').write('\n'.join(lines))
if lab:
    place = "(u.protocol === 'http:' && u.hostname === '127.0.0.1')"      # any port: tests that run side by side each have their own school
    m['name'] = 'Nexus Extension (invented school)'; m['host_permissions'].append('http://127.0.0.1/*'); m['content_security_policy']['extension_pages'] += ' http://127.0.0.1:*'
    for c in m['content_scripts'] + m['web_accessible_resources']: c['matches'] += [x.replace('https://*.schoology.com', 'http://127.0.0.1') for x in c['matches']]
    for f, old, new in (('src/scanner.js', "u.origin !== origin || u.protocol !== 'https:'", f"u.origin !== origin || (u.protocol !== 'https:' && !{place})"),
                        ('src/background.js', "    return u.protocol === 'https:' && /^(?!www", f"    if {place} return u.origin;\n    return u.protocol === 'https:' && /^(?!www"),
                        ('src/guard.js', "{ url: 'https://*.schoology.com/*' }", "{ url: ['https://*.schoology.com/*', 'http://127.0.0.1/*'] }"),
                        ('src/core/util.js', "const u = new URL(url); return u.protocol === 'https:' && /(^|", f"const u = new URL(url); if {place} return true; return u.protocol === 'https:' && /(^|"),
                        ('src/core/sync.js', r'(sgy:[\w.-]+\/[\w/.-]{1,240}|crs:[\w.-]+', r'(sgy:[\w.:-]+\/[\w/.-]{1,240}|crs:[\w.:-]+')):      # its address has a port
        p = os.path.join(out, f); s = open(p).read(); assert s.count(old) == 1, f'{f} changed: look at this script'; open(p, 'w').write(s.replace(old, new))
json.dump(m, open(os.path.join(out, 'manifest.json'), 'w'), indent=2)
open(os.path.join(out, '.made'), 'w').write('lab' if lab else 'real')
