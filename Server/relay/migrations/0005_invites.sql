-- A friend asks a friend into their game. One per pair: a new one replaces the last. They
-- only count for a few minutes (INVITE_MINUTES in src/invites.ts).
CREATE TABLE invites (
  -- Who is asked.
  profile TEXT NOT NULL,
  sender TEXT NOT NULL,
  -- The room to join.
  code TEXT NOT NULL,
  sent INTEGER NOT NULL,
  PRIMARY KEY (profile, sender)
) WITHOUT ROWID;
CREATE INDEX invites_by_sender ON invites (sender);
CREATE INDEX invites_by_sent ON invites (sent);
