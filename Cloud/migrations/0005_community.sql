-- Community: who sends things in, how they are found, and what helps to look at them. Nobody here has an email address, a school or an account: a creator is a random number,
-- a secret that only their own device has (kept here as a hash), and a name they chose.
CREATE TABLE creators (id TEXT PRIMARY KEY, proof TEXT NOT NULL, name TEXT NOT NULL DEFAULT '', wants TEXT NOT NULL DEFAULT '', plain TEXT NOT NULL DEFAULT '', badges TEXT NOT NULL DEFAULT '', given TEXT NOT NULL DEFAULT '', quiet INTEGER NOT NULL DEFAULT 0,
  state TEXT NOT NULL DEFAULT 'open', strikes INTEGER NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, changed INTEGER NOT NULL);
CREATE INDEX creators_plain ON creators (plain);
ALTER TABLE items ADD COLUMN uses INTEGER NOT NULL DEFAULT 0;
ALTER TABLE items ADD COLUMN picked INTEGER NOT NULL DEFAULT 0;
-- When it was first seen by others, and for a schedule the last day of its school year.
ALTER TABLE items ADD COLUMN shown INTEGER NOT NULL DEFAULT 0;
ALTER TABLE items ADD COLUMN until TEXT NOT NULL DEFAULT '';
-- The same look always has the same print, so a copy of somebody else's is noticed.
ALTER TABLE items ADD COLUMN print TEXT NOT NULL DEFAULT '';
-- Reports older than this were looked at and found to be nothing.
ALTER TABLE items ADD COLUMN cleared INTEGER NOT NULL DEFAULT 0;
-- Why it was taken away, and the one answer its maker may give to that.
ALTER TABLE items ADD COLUMN why TEXT NOT NULL DEFAULT '';
ALTER TABLE items ADD COLUMN appeal TEXT NOT NULL DEFAULT '';
ALTER TABLE revisions ADD COLUMN hints TEXT NOT NULL DEFAULT '';
ALTER TABLE reports ADD COLUMN contact TEXT NOT NULL DEFAULT '';
-- What an entry is found by: the beginnings of its words, its tags (#calm) and its base (#dark). Only what others may see is in here, so a search reads a few rows and never the whole list.
CREATE TABLE finds (kind TEXT NOT NULL, word TEXT NOT NULL, item TEXT NOT NULL REFERENCES items (id) ON DELETE CASCADE, PRIMARY KEY (kind, word, item)) WITHOUT ROWID;
CREATE INDEX finds_item ON finds (item);
CREATE INDEX items_new ON items (kind, state, shown, id);
CREATE INDEX items_used ON items (kind, state, uses, id);
CREATE INDEX items_picked ON items (kind, state, picked);
CREATE INDEX items_print ON items (print);
