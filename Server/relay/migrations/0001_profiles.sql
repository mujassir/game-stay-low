-- Player profiles and friends (#71).

-- One row per player. `id` is the public player ID (8 characters, shown as 7KQ4-M2XP).
CREATE TABLE profiles (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  -- The name folded for searching: see nameKey().
  name_key TEXT NOT NULL,
  -- 1: others can find this player by name. The ID always finds them.
  findable INTEGER NOT NULL DEFAULT 1,
  -- SHA-256 of the secret the phone keeps, to get the profile back after a reinstall.
  secret_hash TEXT NOT NULL UNIQUE,
  created INTEGER NOT NULL
) WITHOUT ROWID;
CREATE INDEX profiles_by_name ON profiles (name_key) WHERE findable = 1;

-- Which profile each relay player id (one per App Attest key) belongs to.
CREATE TABLE devices (
  pid TEXT PRIMARY KEY,
  profile TEXT NOT NULL
) WITHOUT ROWID;
CREATE INDEX devices_by_profile ON devices (profile);

-- Two rows per pair, one from each side.
CREATE TABLE friends (
  profile TEXT NOT NULL,
  friend TEXT NOT NULL,
  -- 'friends', 'sent' (profile asked friend) or 'received' (friend asked profile).
  state TEXT NOT NULL,
  -- Seen only by `profile`.
  nickname TEXT,
  pinned INTEGER NOT NULL DEFAULT 0,
  since INTEGER NOT NULL,
  PRIMARY KEY (profile, friend)
) WITHOUT ROWID;
CREATE INDEX friends_by_friend ON friends (friend);
