-- Sums by the day, kept so that the dashboard can look further back than Cloudflare does (32 days). A number and its name, nothing about anybody.
CREATE TABLE stats (day TEXT NOT NULL, source TEXT NOT NULL, name TEXT NOT NULL, n REAL NOT NULL, PRIMARY KEY (day, source, name)) WITHOUT ROWID;
