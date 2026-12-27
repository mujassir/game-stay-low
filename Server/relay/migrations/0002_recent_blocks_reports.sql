-- Recently played, blocks and reports (#66, #71).

-- Who shared an online room, one row from each side. By relay player id, not profile, as a
-- player may only make a profile later; `devices` leads to it.
CREATE TABLE recent (
  pid TEXT NOT NULL,
  other TEXT NOT NULL,
  played INTEGER NOT NULL,
  PRIMARY KEY (pid, other)
) WITHOUT ROWID;
CREATE INDEX recent_by_other ON recent (other);

CREATE TABLE blocks (
  profile TEXT NOT NULL,
  blocked TEXT NOT NULL,
  since INTEGER NOT NULL,
  PRIMARY KEY (profile, blocked)
) WITHOUT ROWID;
CREATE INDEX blocks_by_blocked ON blocks (blocked);

CREATE TABLE reports (
  reporter TEXT NOT NULL,
  reported TEXT NOT NULL,
  -- Days since 1970: one report per pair per day.
  day INTEGER NOT NULL,
  -- 'name', 'voice', 'cheating' or 'other'.
  reason TEXT NOT NULL,
  -- As it was then: they may change it.
  reported_name TEXT NOT NULL,
  created INTEGER NOT NULL,
  PRIMARY KEY (reporter, reported, day)
) WITHOUT ROWID;
CREATE INDEX reports_by_reported ON reports (reported, created);
CREATE INDEX reports_by_created ON reports (created);
