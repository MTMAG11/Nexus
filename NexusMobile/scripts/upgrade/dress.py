"""Gives World History a colour and a picture, as its owner would have, in a store that an older version wrote. Used by upgrade-check.sh."""
import glob, json, sqlite3, sys
n = 0
for p in glob.glob(sys.argv[1] + '/**/nexus.sqlite', recursive=True):
    c = sqlite3.connect(p)
    for i, j in c.execute("SELECT id, json FROM records WHERE kind='course'").fetchall():
        d = json.loads(j)
        if d['name'].startswith('World History'): d.update(colorHex='#123456', cover='lib:px-ramen'); n += c.execute("UPDATE records SET json=? WHERE kind='course' AND id=?", (json.dumps(d), i)).rowcount
    c.commit(); c.close()
sys.exit(0 if n == 1 else 'dressed %d courses, not one' % n)
