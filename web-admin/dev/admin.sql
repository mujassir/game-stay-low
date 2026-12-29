-- Local only (npm run db:seed): sign in as dev@example.com. `wrangler dev` prints where it saved the mail with the code.
INSERT OR IGNORE INTO admins (email, role, created) VALUES ('dev@example.com', 'system_admin', unixepoch() * 1000);
