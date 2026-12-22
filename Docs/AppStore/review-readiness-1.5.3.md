# App Review readiness: Stay Low 1.5.3 (5)

Checked on December 21, 2026: build 3 first, then the fixes in build 4. Updated December 22 for build 5, which removes gender. Checked against the App Review Guidelines, the code at 5ebdb90, the archived build, the production relay's code and the website. Focus: what changed since 1.5.2 (online play over the relay, voice chat, profiles, friends, block and report).

**Verdict: the app and relay are ready; the submission isn't yet.** The production relay is deployed and needs no change for build 5. Still open: publish the website pages (built, see `website-1.5.3.md`; check first that support@mujassir.com receives mail), upload build 5, and the "you" items below.

**Not checked:** App Store Connect (it asked for sign-in), and friends, profiles and voice on a real iPhone against production.

## Checklist

| Area | Guideline | Status |
|---|---|---|
| Privacy policy | 5.1.1(i) | **Built, to publish (you).** The live page still says "None" is collected. The new one is on the site branch `staylow-1.5.3-legal`. |
| Privacy policy link in the app | 5.1.1(i) | **Fixed.** Settings, and on the Make a Profile page. |
| App Privacy answers | 5.1.1, 5.1.2 | **Blocker, to do (you).** Last known answer: Data Not Collected. Suggested answers below. |
| Privacy manifest | 5.1.1 | **Fixed.** User ID, Contacts and Other User Content, linked, not tracking (Other Data went with gender in build 5); system boot time 35F9.1. |
| Blocking | 1.2 | **Fixed.** Blocked players can't join a room the other is in. Blocking in a room removes them (captain) or leaves the team (guest). |
| Reporting | 1.2 | **Fixed.** Report and Block in "…" next to each online player, in the lobby and the match lobby. |
| Name filter | 1.2 | **Fixed.** The app filters names in rooms and nearby, coming and going. The word list covers some other languages, not all. |
| Acting on reports | 1.2 | **To do (you).** The new pages promise a review within 24 hours. Someone has to read the reports daily; nobody is told of new ones. A player can now be suspended: see the relay README, "Reports". |
| Contact details | 1.2, 1.5 | **To do (you).** The new pages give support@mujassir.com. Check that it receives mail before publishing. The live support page is public GitHub issues only. |
| Terms of use | 1.2 | **Built, to publish (you).** The app links to /staylow/terms/, which is a 404 until then. |
| Profile made without asking | 5.1.1(ii), 5.1.2 | **Fixed.** Nothing is sent until the player taps Make It; Find me by name starts off. |
| Gender | 5.1.1(iii) | **Fixed.** Removed in build 5: not asked for, sent or shown. The relay still accepts the field from build 4, but production held no profiles on December 22. |
| Minimum age | 1.2, 5.1.1 | **To confirm (you).** The new pages say 13 for online play, as a working choice. The app never asks for an age or mentions one. |
| Age rating | 2.3.6 | **To do (you).** Now 4+. Answer the questions about user content and chat again for voice chat and finding players. The rating may go up. |
| Account deletion | 5.1.1(v) | OK. Settings > Delete Profile, removes it from the server. |
| Sign in with Apple | 4.8 | Not applicable. No third-party sign-in. |
| Microphone text | 5.1.1 | OK. Specific, asked when a teammate joins; the game works without it. |
| Camera text | 5.1.1 | OK. Needed only because WebRTC contains camera code; never asked for. Explain it in the notes. |
| Local network, location | 5.1.1 | OK. Unchanged since 1.4.5. |
| Purchases | 3.1.1 | OK. None; rings and gems are earned. |
| Encryption | — | **To check (you).** `ITSAppUsesNonExemptEncryption = NO`, but WebRTC brings its own encryption (BoringSSL) rather than Apple's. Check the export answers, and whether France needs a declaration. |
| Two devices needed | 2.1 | **To do (you).** Reviewers have one device, so record a video on two real iPhones (shot list below). |
| Production tested | 2.1 | **To do (you).** App Attest, friends and voice from the TestFlight build. |
| Support, privacy, join pages | 1.5 | HTTP 200, invite links file is right. The new support page covers online play; the live one doesn't until it is published. |
| 1.5.2 | — | **To check (you).** Submitted December 19; the US store lookup still shows 1.4.6. 1.5.3 can't be submitted while 1.5.2 is in review. |
| Screenshots | 2.3.3 | **To check.** The ones in the repo are from 1.5.2; the Arcade screen has changed. |

## Suggested App Privacy answers

App Functionality only, no tracking. "Linked" because it all hangs on one player profile.

| Data | Apple's type |
|---|---|
| Player ID and player name | Identifiers: User ID |
| Friends, requests, blocks, recently played | Contacts (Apple counts a social graph here) |
| Avatar, nicknames for friends, reports | User Content: Other User Content |
| Voice | Not collected, as long as it's only passed on live and never recorded |

## Screen recording: what to record

Two real iPhones on the TestFlight build. Record phone A, with phone B in view or on a second recording.

1. Open the game, then Settings: player card, Edit, Find me by name, Privacy Policy link.
2. Arcade > Invite, share the link. Phone B opens it and joins.
3. Allow the microphone. Talk both ways, mute, silence the other player.
4. Report and block the other player from the lobby.
5. Play a short match and show the result.
6. Friends > Find Players, send and accept a request, then report and block.
7. Settings > Delete Profile.

## Review notes for 1.5.3, draft

Every line must be true of the build submitted. Notes have a 4,000-character limit, so this replaces the 1.5.2 section.

```
NEW IN 1.5.3: ONLINE PLAY, VOICE CHAT, FRIENDS
Online play needs two devices; the attached video shows it. Arcade > Invite shares a link or code, and the other device joins with Enter Code. There is no random matching: players only meet through a code or link.
Voice chat is live between players in the same room and is never recorded. The microphone is asked for when someone joins; without it you can still listen and play. The camera is never used: the text is there because the WebRTC library contains camera code.
Profiles: no sign-up or password. The first time someone plays online or opens Friends, the app asks to make a profile: a name, and whether others can find it by name (off by default).
Safety: offensive names are refused. Report and Block are in "..." next to a player in the lobby and in Friends. Blocked players can't find, ask or join each other. We review reports within 24 hours [keep only if the owner agrees to it].
Delete: Settings > Delete Profile removes the profile, friends and blocks from our server.
Services: our own server on Cloudflare (rooms, profiles, voice relay), Apple App Attest and Game Center (leaderboards). No ads, analytics or purchases.
```
