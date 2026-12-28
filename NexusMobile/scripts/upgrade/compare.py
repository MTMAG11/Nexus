"""What an older version stored against what is there after the newer one has opened it: every value, not counts. See upgrade-check.sh."""
import glob, json, os, re, sqlite3, sys
from functools import reduce
old, new, scheme = sys.argv[1:]; bad = 0
TOP = os.path.dirname(os.path.abspath(__file__)) + '/../../../'; hexes = lambda f, start: re.findall('#[0-9a-fA-F]{6}', open(TOP + f).read().split(start, 1)[1].split(']', 1)[0])
COLORS = hexes('Shared/Sources/NexusCore/Models/Models.swift', 'static let colors = ['); USUAL = [c.lower() for c in hexes('NexusExtension/src/core/assignments.js', 'const PALETTE = [')]
def check(n, ok, d=''):
    global bad; bad += not ok; print(('ok   ' if ok else 'FAIL ') + n + ('' if ok else ' -> ' + str(d)[:500]))
def lost(a, b, path=''):
    """What is in a and not the same in b. New fields in b are no loss."""
    if isinstance(a, dict) and isinstance(b, dict): return [x for k in a for x in ([f'{path}.{k} is gone'] if k not in b and a[k] not in (None, [], {}, '') else lost(a[k], b[k], f'{path}.{k}') if k in b else [])]
    return [] if a == b else [f'{path}: {str(a)[:80]} became {str(b)[:80]}']
if scheme == 'NexusMobile':
    root = 'Application Support/Nexus/'; dbs = [os.path.relpath(p, old) for p in glob.glob(f'{old}/{root}**/nexus.sqlite', recursive=True)]; check('two accounts were stored', len(dbs) == 2, dbs)
    dressed = [c for db in dbs for c, in sqlite3.connect(f'{old}/{db}').execute("SELECT json FROM records WHERE kind='course'") if json.loads(c)['colorHex'] == '#123456']; check('a course had a chosen colour and picture', len(dressed) == 1, dressed)
    for db in dbs:
        def rows(base):
            c = sqlite3.connect(f'{base}/{db}'); t = [r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'")]
            return {n: c.execute(f'SELECT * FROM "{n}"').fetchall() for n in t}, {(k, i): json.loads(j) for k, i, j in c.execute('SELECT kind,id,json FROM records')}
        (ta, ra), (tb, rb) = rows(old), rows(new); name = db.split('/')[-2][:8]
        check(f'{name}: no table is gone', set(ta) <= set(tb), set(ta) - set(tb)); gone = [k for k in ra if k not in rb]; check(f'{name}: all {len(ra)} records are there', not gone, gone)
        # Reading Schoology again after the update stamps what it read; what a person made or did must be identical.
        TIMES = {'checkedAt', 'updatedAt', 'modifiedAt', 'lastSeen', 'lastSync', 'fetchedAt', 'seenAt', 'readAt', 'dueText'}        # dueText: Schoology's own words, which differ between its pages
        # A colour nobody chose is made from the course's name (Palette in Models.swift). The combined app's own Schoology tab puts the extension's usual one there; a chosen colour must stay.
        made = lambda c: any(c.get('colorHex') == COLORS[reduce(lambda a, x: (a * 31 + ord(x)) & 0xFFFFFF, n.lower(), 0) % len(COLORS)] for n in [c.get('name') or ''] + (c.get('aliases') or []))
        fine = lambda k, x: x.startswith('.colorHex:') and k[0] == 'course' and made(ra[k]) and str(rb[k].get('colorHex')).lower() in USUAL
        changed = [f'{k[0]} {x}' for k in ra if k in rb for x in lost(ra[k], rb[k]) if x.split(':')[0].split('.')[-1] not in TIMES and not fine(k, x)]; check(f'{name}: and none has another value', not changed, changed)
    for f in [os.path.relpath(p, old) for p in glob.glob(f'{old}/{root}**/*', recursive=True) if os.path.isfile(p) and 'sqlite' not in p]:
        n = f.split('/')[-1]; there = os.path.exists(f'{new}/{f}'); check(f'file kept: {n}', there)
        if there and n == 'history.jsonl': a, b = (open(f'{x}/{f}').read().splitlines() for x in (old, new)); check(f'and its {len(a)} grade readings are the same, new ones after them', a and b[:len(a)] == a, (a[:2], b[:2]))
        if there and n == 'accounts.json': a, b = (json.load(open(f'{x}/{f}')) for x in (old, new)); check('and names the same accounts and sign-ins', not lost(a.get('accounts', a), b.get('accounts', b)), lost(a.get('accounts', a), b.get('accounts', b)))
else:
    files = [os.path.relpath(p, old) for p in glob.glob(f'{old}/**/LocalStorage.db', recursive=True) if 'WebExtensions' in p or 'nexus' in p.lower()]; check('the extension had stored something', files, [p for p in glob.glob(f'{old}/**/*', recursive=True) if 'xtension' in p][:8])
    for f in files:
        def kv(base): return dict(sqlite3.connect(f'{base}/{f}').execute('SELECT key, value FROM extension_storage'))
        a, b = kv(old), kv(new); check(f'all {len(a)} stored parts are there', set(a) <= set(b), set(a) - set(b))
        for k in a:
            if any(w in k.lower() for w in ('data', 'history', 'notes', 'setting', 'bookmark', 'complete', 'course', 'item')): 
                x, y = json.loads(a[k]), json.loads(b.get(k, 'null')); check(f'{k.split("|")[0][:40]} is unchanged', not lost(x, y), lost(x, y))
sys.exit(1 if bad else 0)
