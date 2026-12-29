-- Local only (npm run db:seed): 80 made-up players, with friends, games, reports and a suspension.
DELETE FROM profiles; DELETE FROM devices; DELETE FROM friends; DELETE FROM recent; DELETE FROM reports; DELETE FROM bans; DELETE FROM blocks; DELETE FROM push_tokens; DELETE FROM links;
WITH RECURSIVE n (i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM n WHERE i < 79)
INSERT INTO profiles (id, name, name_key, findable, secret_hash, created, avatar, seen, game)
SELECT 'H' || substr('ABCDEFGHJKMNPQRSTUVWXYZ', i / 23 + 1, 1) || substr('ABCDEFGHJKMNPQRSTUVWXYZ', i % 23 + 1, 1) || '648',
  substr('Swift Quick Brave Lucky Quiet ', (i % 5) * 6 + 1, 5) || ' ' || substr('OtterRavenTigerPandaGeckoBisonLemur', (i % 7) * 5 + 1, 5),
  lower(substr('Swift Quick Brave Lucky Quiet ', (i % 5) * 6 + 1, 5) || ' ' || substr('OtterRavenTigerPandaGeckoBisonLemur', (i % 7) * 5 + 1, 5)),
  i % 3 > 0, 'seed-' || i, unixepoch() * 1000 - i * i * 700000, CASE WHEN i % 4 = 0 THEN 'cat' END,
  CASE WHEN i % 9 = 0 THEN unixepoch() * 1000 + 3600000 ELSE unixepoch() * 1000 - i * 5000000 END, CASE WHEN i % 18 = 0 THEN 'playing' END FROM n;
INSERT INTO devices SELECT 'pid-' || id, id FROM profiles;
INSERT INTO devices VALUES ('pid-second', 'HAA648');
INSERT INTO push_tokens SELECT pid, CASE WHEN pid LIKE '%B%' THEN 'fcm' ELSE 'apns' END, 'seed-' || pid, 1, 1, 0, unixepoch() * 1000 FROM devices;
INSERT INTO friends (profile, friend, state, since) SELECT 'HAA648', id, 'friends', created FROM profiles WHERE id LIKE 'HA%' AND id > 'HAA648';
INSERT INTO friends (profile, friend, state, since) SELECT friend, profile, state, since FROM friends;
INSERT INTO recent SELECT 'pid-HAA648', 'pid-' || id, created FROM profiles WHERE id LIKE 'HB%' LIMIT 6;
INSERT INTO reports SELECT id, 'HAA648', (unixepoch() - rowid_ * 86400) / 86400, substr('name    voice   cheatingother   ', (rowid_ % 4) * 8 + 1, 8), 'Old Name', (unixepoch() - rowid_ * 86400) * 1000
  FROM (SELECT id, row_number() OVER (ORDER BY id) AS rowid_ FROM profiles WHERE id LIKE 'HB%');
UPDATE reports SET reason = trim(reason);
INSERT INTO reports VALUES ('HAA648', 'HAD648', unixepoch() / 86400, 'cheating', 'Lucky Panda', unixepoch() * 1000);
INSERT INTO links VALUES ('email', 'seed', 'HAA648', NULL, unixepoch() * 1000), ('gamecenter', 'seed', 'HAA648', NULL, unixepoch() * 1000);
INSERT INTO bans VALUES ('pid-HAD648', unixepoch() * 1000), ('pid-gone', unixepoch() * 1000 - 864000000);
