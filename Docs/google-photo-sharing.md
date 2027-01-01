# Show my Google photo to friends

Status: **not going ahead.** Decided 2026-12-31: photos stay on the player's own phone and nothing is stored on our server, because of the rules on children's photos, privacy and reported pictures. The code written for it was removed before any commit or deploy. The rest of this page is kept in case the idea comes back.

What the iPhone app does instead: the player picks a photo from the phone or uses their Google photo, and signing in with Google brings that photo when they have none. Only they see it, on that phone; everyone else sees the avatar.

Today the photo is on the player's own phone only. This adds one question, so friends can see it too.

## What the player sees

1. Edit Player → pencil → **Use my Google photo** → Google's page, as now.
2. The photo is kept on the phone at once, as now. Then the question:

   > **Show this to friends?**
   > Other players keep seeing your avatar. You can change this any time.
   >
   > **Show to friends** · **Only me**

3. **Only me**, or closing the question: nothing leaves the phone.
4. **Show to friends**: "Checking…" for a moment, then "Friends see your photo."
5. To change it later, the Your Photo card says who sees the photo, with **Change who sees it** under it. That opens the same question, and so does tapping the **Others see** (or **Friends see**) picture, which has a small pencil.

| What happens | Result |
|---|---|
| The check refuses the photo | "This photo can't be shown to friends." It stays on the player's own phone |
| No connection, or the check doesn't answer | Not shared. "Couldn't share it. Try again." |
| Another photo is picked | The question comes again; the old photo stops showing to friends |
| Remove photo, log out, or delete profile | Deleted from the relay too |
| A new phone | The player picks the photo again. Friends keep seeing the shared one until then, and **Change who sees it** can stop that |

Log out deletes the shared photo because the player has left this phone and could not take it back from there.

## Where friends see it

Friends list, the friend's page, invites, and the team and match results when a friend is in them.

Everyone else sees the avatar: search, recent players, friend requests and strangers in a match. Older versions of the app also show the avatar.

## Rules on the relay

- **Who:** only a player whose friendship is accepted on both sides. The relay checks this each time the photo is asked for, so the photo has no public address.
- **Unfriended or blocked:** they can't get it any more, and their app drops its copy when the friends list next loads.
- **Size:** a 512 × 512 JPEG, at most 200 KB. The relay refuses anything else.
- **Limit:** 5 new photos a day for each player.
- **Kept:** one photo for each player. A new one replaces it.

## Safety

- **Check before it shows:** an automatic check for adult, violent and similar pictures. No answer from the check means not shared.
- **Report:** "Photo" becomes a fifth reason next to name, voice, cheating and other. The photo is hidden from the friend who reported it at once.
- **Remove:** the web admin shows the reported photo, with a key to remove it and stop that player sharing photos.
- **Block:** works as today.

Apple's guideline 1.2 asks for filtering, reporting, blocking and timely answers wherever players share their own content.

## What has to be built

| Part | Work |
|---|---|
| Cloudflare | One R2 bucket each for staging and production |
| Relay | Share, fetch and delete a photo; the check; the report reason; one migration; `photo` on accepted friends |
| Relay clean-up | Delete the photo with the profile, on log out, and when two profiles are joined |
| iPhone | The question, the line on the card, friends' photos with a small cache |
| Web admin | See and remove a reported photo |
| Android | Friends' photos and the same question, after the iPhone version is approved |
| Store | App Store privacy, Play data safety, and the privacy policy: a photo is collected and shown to friends |

## Cost

Prices to be checked again before building.

- **R2:** 10 GB, 1 million writes and 10 million reads a month are free. At about 50 KB a photo, 10 GB is about 200,000 photos.
- **The check**, with Google Cloud Vision SafeSearch: the first 1,000 a month are free, then about $1.50 for each 1,000. It is paid only when a photo is shared.

## Decided 2026-12-31

1. **The check:** Google Cloud Vision SafeSearch, automatic. The photo goes to Google's service for it, and the privacy policy says so.
2. **Reported photos:** hidden from the reporter at once, and from all friends after 2 reports by different players, until someone looks.
3. **Age:** no age question; the photo stays with "Only me" unless the player shares it. Before release, check the game's age rating and the rules for children.
