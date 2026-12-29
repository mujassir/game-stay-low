-- The admin portal's own database. Players stay in the relay's (../Server/relay/migrations).

-- The first system admin is added by hand: see README.md, "Deploy".
CREATE TABLE admins (
  -- Lower case.
  email TEXT PRIMARY KEY,
  -- 'viewer', 'moderator', 'admin' or 'system_admin': see worker/roles.ts.
  role TEXT NOT NULL,
  created INTEGER NOT NULL,
  created_by TEXT
) WITHOUT ROWID;

-- Email codes waiting to be typed in. `id_hash` is SHA-256 of a random id only the browser that
-- asked has; the code is hashed together with that id, so this table alone gives nothing away.
CREATE TABLE login_codes (
  id_hash TEXT PRIMARY KEY,
  email TEXT NOT NULL,
  code_hash TEXT NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  created INTEGER NOT NULL
) WITHOUT ROWID;
CREATE INDEX login_codes_by_email ON login_codes (email, created);

CREATE TABLE sessions (
  id TEXT PRIMARY KEY,
  token_hash TEXT NOT NULL UNIQUE,
  email TEXT NOT NULL,
  browser TEXT NOT NULL,
  created INTEGER NOT NULL,
  used INTEGER NOT NULL
) WITHOUT ROWID;
CREATE INDEX sessions_by_email ON sessions (email);

-- What admins did. Kept a year.
CREATE TABLE audit (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  at INTEGER NOT NULL,
  admin TEXT NOT NULL,
  action TEXT NOT NULL,
  -- A player ID or an admin's email.
  target TEXT,
  -- JSON.
  details TEXT
);
CREATE INDEX audit_by_target ON audit (target, id);
CREATE INDEX audit_by_at ON audit (at);

-- Reports about a player up to `at` have been dealt with. The reports stay in the game's database.
CREATE TABLE reviews (
  player TEXT PRIMARY KEY,
  at INTEGER NOT NULL,
  admin TEXT NOT NULL
) WITHOUT ROWID;

CREATE TABLE notes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  player TEXT NOT NULL,
  text TEXT NOT NULL,
  admin TEXT NOT NULL,
  created INTEGER NOT NULL
);
CREATE INDEX notes_by_player ON notes (player, id);
