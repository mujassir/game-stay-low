-- How many times the apps asked for invites, by day: past a limit they ask less often
-- (FAST_CHECKS_A_DAY in src/invites.ts). No player is in it.
CREATE TABLE checks (
  -- Days since 1970, in UTC.
  day INTEGER PRIMARY KEY,
  count INTEGER NOT NULL
);
