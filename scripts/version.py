#!/usr/bin/env python3
"""The one place Nexus's public version lives: version.json at the repository root.

  version.py show     print what every platform will be given
  version.py sync     write the derived files (extension manifest, Desk Config/Version.xcconfig)
  version.py check    fail if a derived file is out of date or a number breaks its platform's rules
  version.py get NAME ecosystem | manifest | marketing | build | zip   (for scripts)

Public version: 1.x (milestone), 1.x.x (feature or architecture), 1.x.x.x (fix to the previous release).
Platforms do not all accept that shape, so each gets its own number, derived or recorded here:
  Chrome manifest "version"  1-4 integers, each 0-65535. Recorded in version.json and must rise with every release.
  Apple CFBundleShortVersionString  at most 3 integers, so the first three public components. A fourth component
                                     (1.4.1.1) is carried by the build number instead.
  Apple CFBundleVersion  one integer, recorded, must rise with every release and is never reset.
Sync protocols and database schemas have their own numbers in code; nothing here gates them.
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
V = json.load(open(os.path.join(ROOT, 'version.json')))
MANIFEST = os.path.join(ROOT, 'NexusExtension', 'manifest.json')
XCCONFIG = os.path.join(ROOT, 'NexusDesk', 'Config', 'Version.xcconfig')
PUBLIC = re.compile(r'^1(\.\d+){1,3}$')

def tup(s): return tuple(int(x) for x in s.split('.'))
def marketing(): return '.'.join(V['ecosystem'].split('.')[:3])
def xcconfig_text():
    return ('// Generated from version.json by scripts/version.py. Do not edit; run: scripts/version.py sync\n'
            'MARKETING_VERSION = %s\nCURRENT_PROJECT_VERSION = %d\n' % (marketing(), V['desk']['build']))

def manifest_text(t):
    t = re.sub(r'("version"\s*:\s*")[^"]*(")', lambda m: m.group(1) + V['extension']['manifest'] + m.group(2), t, count=1)
    return re.sub(r'("version_name"\s*:\s*")[^"]*(")', lambda m: m.group(1) + V['ecosystem'] + m.group(2), t, count=1)

def problems():
    p = []
    eco, man, build = V['ecosystem'], V['extension']['manifest'], V['desk']['build']
    if not PUBLIC.match(eco): p.append('ecosystem version %r is not 1.x, 1.x.x or 1.x.x.x' % eco)
    if not re.fullmatch(r'\d+(\.\d+){0,3}', man) or any(int(x) > 65535 for x in man.split('.')): p.append('manifest version %r is not valid for Chrome' % man)
    if not isinstance(build, int) or build < 1: p.append('desk build must be a positive integer')
    last = V['history'][-1] if V['history'] else None
    if last:
        if PUBLIC.match(eco) and tup(eco) < tup(last['ecosystem']): p.append('ecosystem version went backwards')
        if tup(man) <= tup(last['extensionManifest']): p.append('manifest version %s must be above the last release (%s) or Chrome will not upgrade' % (man, last['extensionManifest']))
        if build <= last['deskBuild']: p.append('desk build %d must be above the last release (%d); build numbers are never reset' % (build, last['deskBuild']))
    try:
        m = json.load(open(MANIFEST))
        if m.get('version') != man or m.get('version_name') != eco: p.append('NexusExtension/manifest.json is out of date: run scripts/version.py sync')
    except Exception as e: p.append('manifest unreadable: %s' % e)
    if not os.path.exists(XCCONFIG) or open(XCCONFIG).read() != xcconfig_text(): p.append('NexusDesk/Config/Version.xcconfig is out of date: run scripts/version.py sync')
    return p

cmd = sys.argv[1] if len(sys.argv) > 1 else 'show'
if cmd == 'show':
    print('Public version      %s' % V['ecosystem'])
    print('Chrome manifest     version %s, version_name %s' % (V['extension']['manifest'], V['ecosystem']))
    print('Nexus Desk          %s (build %d)' % (marketing(), V['desk']['build']))
elif cmd == 'get':
    print({'ecosystem': V['ecosystem'], 'manifest': V['extension']['manifest'], 'marketing': marketing(), 'build': V['desk']['build'],
           'zip': 'Nexus-Extension-%s-beta.zip' % V['ecosystem']}[sys.argv[2]])
elif cmd == 'sync':
    os.makedirs(os.path.dirname(XCCONFIG), exist_ok=True)
    open(XCCONFIG, 'w').write(xcconfig_text())
    t = open(MANIFEST).read(); n = manifest_text(t)
    if n != t: open(MANIFEST, 'w').write(n)
    print('Synced version.json to the manifest and Version.xcconfig.')
elif cmd == 'check':
    p = problems()
    for x in p: print('FAIL: ' + x)
    if not p: print('Version checks passed (%s).' % V['ecosystem'])
    sys.exit(1 if p else 0)
else:
    sys.exit(__doc__)
