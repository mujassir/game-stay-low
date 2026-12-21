-- Players suspended for breaking the rules (#66), by relay player id, so a deleted and
-- remade profile stays suspended. How to: README, "Reports".
CREATE TABLE bans (
  pid TEXT PRIMARY KEY,
  since INTEGER NOT NULL
) WITHOUT ROWID;
