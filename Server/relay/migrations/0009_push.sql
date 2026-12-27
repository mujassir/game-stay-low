-- Push notifications (src/push.ts): where to reach each phone, and what its player wants to hear.

-- By relay player id, one per phone; `devices` leads to the profile.
CREATE TABLE push_tokens (
  pid TEXT PRIMARY KEY,
  -- 'apns', 'apns-sandbox' (installed from Xcode) or 'fcm'.
  platform TEXT NOT NULL,
  token TEXT NOT NULL UNIQUE,
  -- Friends' game invites; friend requests and answers; invites from recent players who aren't friends.
  invites INTEGER NOT NULL,
  friends INTEGER NOT NULL,
  strangers INTEGER NOT NULL,
  updated INTEGER NOT NULL
) WITHOUT ROWID;
CREATE INDEX push_tokens_by_updated ON push_tokens (updated);

-- When someone last caused a notification for someone else, so nobody can flood a phone.
CREATE TABLE pushes (
  profile TEXT NOT NULL,
  sender TEXT NOT NULL,
  kind TEXT NOT NULL,
  sent INTEGER NOT NULL,
  PRIMARY KEY (profile, sender, kind)
) WITHOUT ROWID;
CREATE INDEX pushes_by_sender ON pushes (sender);
CREATE INDEX pushes_by_sent ON pushes (sent);

-- Our signed pass for Apple, good for an hour. Apple refuses senders that make new ones too
-- often, so every copy of the relay shares this one.
CREATE TABLE push_passes (
  key_id TEXT PRIMARY KEY,
  pass TEXT NOT NULL,
  made INTEGER NOT NULL
) WITHOUT ROWID;
