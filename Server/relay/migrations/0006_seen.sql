-- When the player's app last asked for invites, in ms: the green dot (src/online.ts).
-- 0: not since this was added.
ALTER TABLE profiles ADD COLUMN seen INTEGER NOT NULL DEFAULT 0;
