-- What the player sees of a linked account, to know which one it is: a masked email address
-- ("mu•••r@gmail.com", never the whole one) or the account's name there. Null for links from
-- before this, until the account is linked again.
ALTER TABLE links ADD COLUMN label TEXT;
-- The masked address a code went to, for the link it becomes.
ALTER TABLE email_codes ADD COLUMN label TEXT;
