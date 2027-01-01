#!/usr/bin/env python3
"""The one place Nexus's versions live: version.json at the repository root. Two tracks (docs/versioning.md):

  extension  the Chrome extension and its Safari build. One number, `public`, for people and for Chrome
  native     Nexus Desk (Mac) and Nexus Mobile (iPhone, iPad). Both head for `target`; Mobile counts 0.x until it gets there

  version.py show           what every platform is given
  version.py sync           write the derived files (manifest, Desk's and Mobile's Version.xcconfig)
  version.py check          fail if a derived file is stale, a number breaks its platform's rules or goes backwards
  version.py build "note"   the next native build number, for a build that is tried on a device or handed to somebody; writes the files
  version.py get NAME       extension | manifest | desk | mobile | marketing | build | zip   (for scripts)

`extension.hold` pins the extension to the version in progress: until the owner publishes it every build is that number, and builds are told apart by commit and by the
dated folder their package is kept in (NexusExtension/scripts/archive.sh). After that the next number is set in both (1.x.x.1 for small fixes, 1.x.2 for more).

Public numbers have two to four parts: 1.x, 1.x.x (feature), 1.x.x.x (small public update). Not every platform takes four:
  Chrome manifest "version"         1-4 integers up to 65535: the public number itself. It had one of its own, always ahead, until the restart of 2026-12-30.
  Apple CFBundleShortVersionString  at most three, so the first three; the build number carries the fourth (1.5.0.1 is 1.5.0, a higher build).
  Apple CFBundleVersion             one integer for Desk and Mobile together, never reset.
`milestones` and `builds` are development; `history` is what was completed under a release number. Nothing else in the code compares these numbers.
"""
import datetime, json, os, re, sys

ROOT = os.environ.get('NEXUS_VERSION_ROOT') or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))     # the variable is for the test
at = lambda *p: os.path.join(ROOT, *p)
V = json.load(open(at('version.json')))
MANIFEST = at('NexusExtension', 'manifest.json')
CONFIGS = {'desk': at('NexusDesk', 'Config', 'Version.xcconfig'), 'mobile': at('NexusMobile', 'Config', 'Version.xcconfig')}
PUBLIC = re.compile(r'^\d+(\.\d+){1,3}$')

def tup(s): return tuple(int(x) for x in s.split('.'))
def apple(s): return '.'.join((s.split('.') + ['0'])[:3])
def shown(app): return V['native']['target'] if app == 'desk' else V['native']['mobile']
def config(app):
    return ('// Generated from version.json by scripts/version.py. Do not edit; run: scripts/version.py sync\n'
            'MARKETING_VERSION = %s\nCURRENT_PROJECT_VERSION = %d\n' % (apple(shown(app)), V['native']['build']))

def manifest_text(t):
    t = re.sub(r'("version"\s*:\s*")[^"]*(")', lambda m: m.group(1) + V['extension']['public'] + m.group(2), t, count=1)
    return re.sub(r'("version_name"\s*:\s*")[^"]*(")', lambda m: m.group(1) + V['extension']['public'] + m.group(2), t, count=1)

def problems():
    p = []; e, n, last = V['extension'], V['native'], V['history'][-1]
    for name, s in (('extension', e['public']), ('native target', n['target']), ('mobile', n['mobile'])):
        if not PUBLIC.match(s): p.append('%s version %r is not x.x, x.x.x or x.x.x.x' % (name, s))
    if p: return p
    for t in (e, n):
        if t['stage'] not in ('development', 'release'): p.append('stage is development or release, not %r' % t['stage'])
    if 'manifest' in e: p.append('the extension has one number: remove extension.manifest')
    man, build = e['public'], n['build']
    if not re.fullmatch(r'\d+(\.\d+){0,3}', man) or any(int(x) > 65535 for x in man.split('.')): p.append('manifest version %r is not valid for Chrome' % man)
    if e.get('hold') and e['public'] != e['hold']: p.append('the extension stays %s until the owner publishes it (extension.hold, docs/versioning.md); it says %s' % (e['hold'], e['public']))
    if e['stage'] == 'development' and not e.get('hold'): p.append('extension.hold is missing: an unreleased extension keeps one number')
    if tup(e['public']) <= tup(last['ecosystem']): p.append('extension version %s must be above the last release (%s)' % (e['public'], last['ecosystem']))
    if tup(n['mobile']) > tup(n['target']): p.append('mobile %s is past the native target %s' % (n['mobile'], n['target']))
    if n['stage'] == 'release' and n['mobile'] != n['target']: p.append('a native release has one number: mobile is %s, the target %s' % (n['mobile'], n['target']))
    if not isinstance(build, int) or build <= last['deskBuild']: p.append('build %r must be above the last release (%d); build numbers are never reset' % (build, last['deskBuild']))
    b = [x['build'] for x in V['builds']]
    if b != sorted(set(b)): p.append('builds must rise')
    if not b or b[-1] != build: p.append('build %s is not the last one listed under builds' % build)
    for track, now in (('mobile', n['mobile']), ('extension', e['public'])):
        m = V['milestones'][track]; again = [i for i, x in enumerate(m) if x.get('restart')]
        if len(again) > 1: p.append('%s: the count was restarted once, and is not restarted again' % track)
        m = [x['version'] for x in m]; before, m = (m[:again[0]], m[again[0]:]) if again else ([], m)
        if [tup(x) for x in before] != sorted({tup(x) for x in before}): p.append('%s milestones must rise' % track)
        if [tup(x) for x in m] != sorted({tup(x) for x in m}): p.append('%s milestones must rise' % track)
        if not m or m[-1] != now: p.append('%s %s is not the last milestone listed' % (track, now))
    try:
        m = json.load(open(MANIFEST))
        if m.get('version') != man or m.get('version_name') != e['public']: p.append('NexusExtension/manifest.json is out of date: run scripts/version.py sync')
    except Exception as x: p.append('manifest unreadable: %s' % x)
    for app, f in CONFIGS.items():
        if not os.path.exists(f) or open(f).read() != config(app): p.append('%s is out of date: run scripts/version.py sync' % os.path.relpath(f, ROOT))
    return p

def sync():
    for app, f in CONFIGS.items():
        os.makedirs(os.path.dirname(f), exist_ok=True)
        if not os.path.exists(f) or open(f).read() != config(app): open(f, 'w').write(config(app))
    t = open(MANIFEST).read(); n = manifest_text(t)
    if n != t: open(MANIFEST, 'w').write(n)

cmd = sys.argv[1] if len(sys.argv) > 1 else 'show'
if cmd == 'show':
    e, n = V['extension'], V['native']
    print('Nexus Extension     %s (%s)' % (e['public'], e['stage']))
    print('Nexus Desk          %s (build %d, %s)' % (n['target'], n['build'], n['stage']))
    print('Nexus Mobile        %s (build %d, %s), heading for %s' % (n['mobile'], n['build'], n['stage'], n['target']))
    print('Last completed      %s: manifest %s, Desk %s (build %d)' % tuple(V['history'][-1][k] for k in ('ecosystem', 'extensionManifest', 'deskMarketing', 'deskBuild')))
elif cmd == 'get':
    print({'extension': V['extension']['public'], 'manifest': V['extension']['public'], 'desk': V['native']['target'], 'mobile': V['native']['mobile'], 'marketing': apple(V['native']['target']),
           'build': V['native']['build'], 'zip': 'Nexus-Extension-%s-beta.zip' % V['extension']['public']}[sys.argv[2]])
elif cmd == 'sync':
    sync(); print('Synced version.json to the manifest and both Version.xcconfig files.')
elif cmd == 'build':
    note = ' '.join(sys.argv[2:]).strip()
    if not note: sys.exit('say what the build is for: version.py build "note"')
    V['native']['build'] += 1; V['builds'].append({'build': V['native']['build'], 'date': datetime.date.today().isoformat(), 'note': note})
    open(at('version.json'), 'w').write(json.dumps(V, indent=2, ensure_ascii=False) + '\n'); sync(); print('build %d' % V['native']['build'])
elif cmd == 'check':
    p = problems()
    for x in p: print('FAIL: ' + x)
    if not p: print('Version checks passed (extension %s, Desk %s, Mobile %s, build %d).' % (V['extension']['public'], V['native']['target'], V['native']['mobile'], V['native']['build']))
    sys.exit(1 if p else 0)
else:
    sys.exit(__doc__)
