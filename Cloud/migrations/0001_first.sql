-- What the service knows. No table holds an address, an email the student did not type into feedback, a school account, a grade or anything out of a synced file.
CREATE TABLE limits (day TEXT NOT NULL, what TEXT NOT NULL, key TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (day, what, key)) WITHOUT ROWID;
CREATE TABLE metrics (day TEXT NOT NULL, name TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (day, name)) WITHOUT ROWID;
CREATE TABLE faults (day TEXT NOT NULL, place TEXT NOT NULL, text TEXT NOT NULL, n INTEGER NOT NULL, last INTEGER NOT NULL, PRIMARY KEY (day, place, text)) WITHOUT ROWID;

-- A recovery code finds its account by a hash made from the code. Nothing else about the account is here.
CREATE TABLE recoveries (find TEXT PRIMARY KEY, account TEXT NOT NULL, day TEXT NOT NULL) WITHOUT ROWID;
CREATE INDEX recoveries_account ON recoveries (account);

CREATE TABLE feedback (id TEXT PRIMARY KEY, made INTEGER NOT NULL, kind TEXT NOT NULL, product TEXT NOT NULL, version TEXT NOT NULL DEFAULT '', platform TEXT NOT NULL DEFAULT '', text TEXT NOT NULL, contact TEXT NOT NULL DEFAULT '',
  about TEXT NOT NULL DEFAULT '{}', receipt TEXT NOT NULL, source TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'new', priority INTEGER NOT NULL DEFAULT 0, tags TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '', reply TEXT NOT NULL DEFAULT '', issue TEXT NOT NULL DEFAULT '', changed INTEGER NOT NULL);
CREATE INDEX feedback_open ON feedback (status, made);
CREATE TABLE feedback_files (feedback TEXT NOT NULL REFERENCES feedback (id) ON DELETE CASCADE, n INTEGER NOT NULL, type TEXT NOT NULL, width INTEGER NOT NULL, height INTEGER NOT NULL, data BLOB NOT NULL, PRIMARY KEY (feedback, n));

-- Themes and school schedules. A revision never changes; what the public sees is the one the owner approved last.
CREATE TABLE items (id TEXT PRIMARY KEY, kind TEXT NOT NULL, owner TEXT NOT NULL, live INTEGER, latest INTEGER NOT NULL, state TEXT NOT NULL DEFAULT 'open', title TEXT NOT NULL DEFAULT '', sort TEXT NOT NULL DEFAULT '', find TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, changed INTEGER NOT NULL);
CREATE INDEX items_list ON items (kind, state, sort, id);
CREATE INDEX items_owner ON items (owner);
CREATE TABLE revisions (item TEXT NOT NULL REFERENCES items (id) ON DELETE CASCADE, rev INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'waiting', data TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', reason TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, PRIMARY KEY (item, rev));
CREATE INDEX revisions_waiting ON revisions (status, made);
CREATE TABLE reports (id TEXT PRIMARY KEY, item TEXT NOT NULL REFERENCES items (id) ON DELETE CASCADE, rev INTEGER NOT NULL, reason TEXT NOT NULL, text TEXT NOT NULL DEFAULT '', source TEXT NOT NULL, made INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'new', UNIQUE (item, source));

-- What programs ask about: versions (signed elsewhere, see docs/updates.md), notices and switches.
CREATE TABLE releases (product TEXT NOT NULL, channel TEXT NOT NULL, build INTEGER NOT NULL, version TEXT NOT NULL, manifest TEXT NOT NULL, signature TEXT NOT NULL, rollout INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'draft', made INTEGER NOT NULL, PRIMARY KEY (product, channel, build));
CREATE TABLE notices (id TEXT PRIMARY KEY, level TEXT NOT NULL, title TEXT NOT NULL, text TEXT NOT NULL, products TEXT NOT NULL DEFAULT '', starts INTEGER NOT NULL, ends INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'draft', made INTEGER NOT NULL);
-- Every one is off until the owner switches it on in the dashboard, and one that is missing counts as off.
CREATE TABLE flags (name TEXT PRIMARY KEY, value INTEGER NOT NULL, about TEXT NOT NULL DEFAULT '', changed INTEGER NOT NULL) WITHOUT ROWID;
INSERT INTO flags VALUES ('feedback', 0, 'Feedback can be sent', 0), ('publishing', 0, 'Themes and schedules can be sent in', 0), ('accounts', 0, 'New accounts can be made', 0), ('sync', 0, 'Devices can sign in and exchange sealed files', 0);

-- The dashboard: whose passkeys, which sessions, and what was done. The record is only ever added to.
CREATE TABLE keys (id TEXT PRIMARY KEY, name TEXT NOT NULL, public TEXT NOT NULL, counter INTEGER NOT NULL, transports TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, used INTEGER NOT NULL);
CREATE TABLE sessions (hash TEXT PRIMARY KEY, key TEXT NOT NULL, made INTEGER NOT NULL, ends INTEGER NOT NULL, agent TEXT NOT NULL DEFAULT '', used INTEGER NOT NULL DEFAULT 0, sure INTEGER NOT NULL DEFAULT 0) WITHOUT ROWID;
CREATE TABLE challenges (hash TEXT PRIMARY KEY, kind TEXT NOT NULL, ends INTEGER NOT NULL) WITHOUT ROWID;
CREATE TABLE audit (n INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER NOT NULL, who TEXT NOT NULL, what TEXT NOT NULL, target TEXT NOT NULL DEFAULT '', detail TEXT NOT NULL DEFAULT '');
CREATE TRIGGER audit_stays BEFORE UPDATE ON audit BEGIN SELECT RAISE(ABORT, 'the record is not changed'); END;
CREATE TRIGGER audit_keeps BEFORE DELETE ON audit WHEN OLD.at > (unixepoch() - 31536000) * 1000 BEGIN SELECT RAISE(ABORT, 'the record is kept for a year'); END;
