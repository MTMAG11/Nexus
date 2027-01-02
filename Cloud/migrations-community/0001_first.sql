-- Community, in a database of its own: what it holds and what it uses cannot take the room that feedback needs. Nobody here has an email address, a school or an account: a creator is a
-- random number, a secret that only their own device has (kept here as a hash), and a name they chose.
CREATE TABLE creators (id TEXT PRIMARY KEY, proof TEXT NOT NULL, name TEXT NOT NULL DEFAULT '', wants TEXT NOT NULL DEFAULT '', denied INTEGER NOT NULL DEFAULT 0, badges TEXT NOT NULL DEFAULT '', given TEXT NOT NULL DEFAULT '', quiet INTEGER NOT NULL DEFAULT 0,
  state TEXT NOT NULL DEFAULT 'open', strikes INTEGER NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, changed INTEGER NOT NULL);
CREATE INDEX creators_wants ON creators (wants) WHERE wants != '';
-- Every name that is shown or asked for, without what makes two look different that read the same. The database itself lets each of them be there once.
CREATE TABLE names (plain TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES creators (id) ON DELETE CASCADE) WITHOUT ROWID;
CREATE INDEX names_owner ON names (owner);
-- What may not come back: a name that was taken away, the look of a theme whose maker was blocked, and for that one day the code of the network it came from.
CREATE TABLE barred (kind TEXT NOT NULL, value TEXT NOT NULL, owner TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, PRIMARY KEY (kind, value)) WITHOUT ROWID;
-- Themes and school schedules. A revision never changes; what the public sees is the one the owner approved last.
-- shown: first seen by others. until: a schedule's last day. print: the same look has the same one. cleared: the revision somebody looked at after reports and left. why, appeal: taken away, and the one answer to that.
CREATE TABLE items (id TEXT PRIMARY KEY, kind TEXT NOT NULL, owner TEXT NOT NULL, live INTEGER, latest INTEGER NOT NULL, state TEXT NOT NULL DEFAULT 'open', title TEXT NOT NULL DEFAULT '', sort TEXT NOT NULL DEFAULT '', find TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, changed INTEGER NOT NULL,
  uses INTEGER NOT NULL DEFAULT 0, picked INTEGER NOT NULL DEFAULT 0, shown INTEGER NOT NULL DEFAULT 0, until TEXT NOT NULL DEFAULT '', print TEXT NOT NULL DEFAULT '', cleared INTEGER NOT NULL DEFAULT 0, why TEXT NOT NULL DEFAULT '', appeal TEXT NOT NULL DEFAULT '');
CREATE INDEX items_list ON items (kind, state, sort, id);
CREATE INDEX items_owner ON items (owner);
CREATE INDEX items_new ON items (kind, state, shown, id);
CREATE INDEX items_used ON items (kind, state, uses, id);
CREATE INDEX items_picked ON items (kind, state, picked);
CREATE INDEX items_print ON items (print);
-- source: the day's code of the network it came from, gone after two days. decided: when somebody looked at it.
CREATE TABLE revisions (item TEXT NOT NULL REFERENCES items (id) ON DELETE CASCADE, rev INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'waiting', data TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', reason TEXT NOT NULL DEFAULT '', hints TEXT NOT NULL DEFAULT '', source TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, decided INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (item, rev));
CREATE INDEX revisions_waiting ON revisions (status, made);
CREATE TABLE reports (id TEXT PRIMARY KEY, item TEXT NOT NULL REFERENCES items (id) ON DELETE CASCADE, rev INTEGER NOT NULL, reason TEXT NOT NULL, text TEXT NOT NULL DEFAULT '', contact TEXT NOT NULL DEFAULT '', source TEXT NOT NULL, place TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'new', UNIQUE (item, source));
CREATE INDEX reports_new ON reports (status, item);
-- What an entry is found by: the beginnings of its words, its tags (#calm) and its base (#dark). Only what others may see is in here, so a search reads a few rows and never the whole list.
CREATE TABLE finds (kind TEXT NOT NULL, word TEXT NOT NULL, item TEXT NOT NULL REFERENCES items (id) ON DELETE CASCADE, PRIMARY KEY (kind, word, item)) WITHOUT ROWID;
CREATE INDEX finds_item ON finds (item);
-- The day's limits and sums, and what Community used of the day's allowance (src/budget.js).
CREATE TABLE limits (day TEXT NOT NULL, what TEXT NOT NULL, key TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (day, what, key)) WITHOUT ROWID;
CREATE TABLE metrics (day TEXT NOT NULL, name TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (day, name)) WITHOUT ROWID;
CREATE TABLE spent (day TEXT PRIMARY KEY, asked INTEGER NOT NULL, read INTEGER NOT NULL, written INTEGER NOT NULL) WITHOUT ROWID;
