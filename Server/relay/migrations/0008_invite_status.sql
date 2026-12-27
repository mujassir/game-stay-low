-- What the asked player's phone says (#98): free, playing or team, and no once they said no.
-- Null until it says anything (an older app never does). Only the sender sees it.
ALTER TABLE invites ADD COLUMN status TEXT;
