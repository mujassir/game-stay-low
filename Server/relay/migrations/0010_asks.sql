-- The online team the player is in, as their app says: open (a place is free), playing (a match is
-- on, with a place for the next one) or full. Null: in none. Only counts while they are online.
ALTER TABLE profiles ADD COLUMN game TEXT;

-- A player asks to join someone's team. One per pair; the times are as for invites (src/asks.ts).
CREATE TABLE asks (
  -- Who is asked: anyone in the team.
  profile TEXT NOT NULL,
  sender TEXT NOT NULL,
  sent INTEGER NOT NULL,
  -- Null until answered: yes (their invite follows) or no.
  status TEXT,
  PRIMARY KEY (profile, sender)
) WITHOUT ROWID;
CREATE INDEX asks_by_sender ON asks (sender);
CREATE INDEX asks_by_sent ON asks (sent);
