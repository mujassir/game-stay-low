-- What a player picks for their card (#71). NULL: not chosen.
-- The avatar is a name from the app's list, like 'cat'; apps show the initial for names they don't know.
ALTER TABLE profiles ADD COLUMN avatar TEXT;
-- 'male' or 'female'. Only friends see it.
ALTER TABLE profiles ADD COLUMN gender TEXT;
