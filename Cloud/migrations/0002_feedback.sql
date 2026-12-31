-- Feedback as the owner works with it: what it is about, what went wrong in the program, which reports say the same, and which wish they belong to.
-- `lead`: the first report this one repeats, or nothing. `same`: a hash of the words, so that the same words sent again are put together. `fixed`: the version that solved it.
ALTER TABLE feedback ADD COLUMN area TEXT NOT NULL DEFAULT '';
ALTER TABLE feedback ADD COLUMN error TEXT NOT NULL DEFAULT '';
ALTER TABLE feedback ADD COLUMN lead TEXT NOT NULL DEFAULT '';
ALTER TABLE feedback ADD COLUMN same TEXT NOT NULL DEFAULT '';
ALTER TABLE feedback ADD COLUMN request TEXT NOT NULL DEFAULT '';
ALTER TABLE feedback ADD COLUMN fixed TEXT NOT NULL DEFAULT '';
UPDATE feedback SET kind = 'general' WHERE kind IN ('appearance', 'other');
CREATE INDEX feedback_made ON feedback (made);
CREATE INDEX feedback_lead ON feedback (lead, made);
CREATE INDEX feedback_same ON feedback (same);
CREATE INDEX feedback_request ON feedback (request);

-- What several students wish for, once, with how far it is.
CREATE TABLE requests (id TEXT PRIMARY KEY, title TEXT NOT NULL, state TEXT NOT NULL DEFAULT 'idea', version TEXT NOT NULL DEFAULT '', text TEXT NOT NULL DEFAULT '', made INTEGER NOT NULL, changed INTEGER NOT NULL);

-- Notes of the owner's own, each with its day. No program ever gets them.
CREATE TABLE notes (n INTEGER PRIMARY KEY AUTOINCREMENT, feedback TEXT NOT NULL REFERENCES feedback (id) ON DELETE CASCADE, at INTEGER NOT NULL, who TEXT NOT NULL, kind TEXT NOT NULL DEFAULT 'note', text TEXT NOT NULL);
CREATE INDEX notes_of ON notes (feedback, n);
INSERT INTO notes (feedback, at, who, text) SELECT id, changed, '', note FROM feedback WHERE note != '';
UPDATE feedback SET note = '' WHERE note != '';
