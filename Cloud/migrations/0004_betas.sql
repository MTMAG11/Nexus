-- The betas the owner offers on the website: what a page shows, and nothing about anybody. Only a row that is 'live' is ever given out.
CREATE TABLE betas (id TEXT PRIMARY KEY, version TEXT NOT NULL, build TEXT NOT NULL DEFAULT '', day TEXT NOT NULL DEFAULT '', url TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', issues TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'draft', made INTEGER NOT NULL, changed INTEGER NOT NULL, published INTEGER NOT NULL DEFAULT 0);
-- Which copy of the extension a report came from: 'beta', 'stable', or nothing when that is not known. Reports from before this have nothing.
ALTER TABLE feedback ADD COLUMN channel TEXT NOT NULL DEFAULT '';
