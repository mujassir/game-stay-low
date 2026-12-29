-- Accounts a player linked to their profile (src/links.ts), so the profile comes back on a
-- new phone, and on the other kind of phone.

CREATE TABLE links (
  -- 'gamecenter', 'apple', 'playgames', 'google' or 'email'.
  provider TEXT NOT NULL,
  -- A keyed hash of the account's ID there (or of the email address): never the ID itself.
  account TEXT NOT NULL,
  profile TEXT NOT NULL,
  -- Sign in with Apple only: its refresh token, to tell Apple when the link goes.
  refresh TEXT,
  created INTEGER NOT NULL,
  PRIMARY KEY (provider, account)
) WITHOUT ROWID;
-- One account of each kind per profile.
CREATE UNIQUE INDEX links_by_profile ON links (profile, provider);

-- The code sent to an email address, one per phone. Good for a few minutes and a few tries.
CREATE TABLE email_codes (
  pid TEXT PRIMARY KEY,
  -- As in `links`.
  account TEXT NOT NULL,
  code_hash TEXT NOT NULL,
  tries INTEGER NOT NULL,
  sent INTEGER NOT NULL
) WITHOUT ROWID;
CREATE INDEX email_codes_by_account ON email_codes (account, sent);
CREATE INDEX email_codes_by_sent ON email_codes (sent);

-- Player IDs of profiles joined into another: never given out again.
CREATE TABLE retired_ids (
  id TEXT PRIMARY KEY,
  -- The profile it became part of.
  joined TEXT NOT NULL,
  since INTEGER NOT NULL
) WITHOUT ROWID;
