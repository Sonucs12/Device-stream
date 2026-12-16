CREATE TABLE IF NOT EXISTS installations (
  id_hash TEXT PRIMARY KEY,
  platform TEXT NOT NULL CHECK(platform IN ('android', 'windows')),
  build INTEGER NOT NULL CHECK(build > 0),
  first_seen TEXT NOT NULL,
  last_seen TEXT NOT NULL
);
