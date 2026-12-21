# App Review readiness: Stay Low 1.5.3 (4)

Checked on December 21, 2026: build 3 first, then the fixes in build 4. Checked against the App Review Guidelines, the code at 5ebdb90, the archived build, the production relay's code and the website. Focus: what changed since 1.5.2 (online play over the relay, voice chat, profiles, friends, block and report).

**Verdict: the app and relay are fixed in the code; not ready to submit yet.** Still open: publish the privacy policy and terms (draft in `website-1.5.3.md`), deploy the relay, upload build 4, and the "you" items below. Build 4 needs the new relay, or Report and Block won't show in the lobby.

**Not checked:** App Store Connect (it asked for sign-in), and friends, profiles and voice on a real iPhone against production.

## Checklist

| Area | Guideline | Status |
|---|---|---|
| Privacy policy | 5.1.1(i) | **Drafted, to publish (you).** The live page (last updated for 1.3.0) still says "None" is collected. New text in `website-1.5.3.md`. |
| Privacy policy link in the app | 5.1.1(i) | **Fixed.** Settings, and on the Make a Profile page. |
| App Privacy answers | 5.1.1, 5.1.2 | **Blocker, to do (you).** Last known answer: Data Not Collected. Suggested answers below. |
| Privacy manifest | 5.1.1 | **Fixed.** User ID, Contacts, Other User Content and Other Data, linked, not tracking; system boot time 35F9.1. |
| Blocking | 1.2 | **Fixed.** Blocked players can't join a room the other is in. Blocking in a room removes them (captain) or leaves the team (guest). |
| Reporting | 1.2 | **Fixed.** Report and Block in "…" next to each online player, in the lobby and the match lobby. |
| Name filter | 1.2 | **Fixed.** The app filters names in rooms and nearby, coming and going. The word list covers some other languages, not all. |
| Acting on reports | 1.2 | **To do (you).** Someone has to read the reports daily; nobody is told of new ones. A player can now be suspended: see the relay README, "Reports". |
| Contact details | 1.2, 1.5 | **To do (you).** Support is public GitHub issues only. Add an email or form that doesn't need a GitHub account. |
| Terms of use | 1.2 | **Drafted, to publish (you).** The app links to /staylow/terms/, which is a 404 until then. |
| Profile made without asking | 5.1.1(ii), 5.1.2 | **Fixed.** Nothing is sent until the player taps Make It; Find me by name starts off. |
| Gender | 5.1.1(iii) | **Risk.** Optional and shown to friends only, but the game doesn't use it for anything. Dropping it is the safest choice. |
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
| Support, privacy, join pages | 1.5 | OK. HTTP 200, invite links file is right. The support page still says "no account" and doesn't mention online play. |
| 1.5.2 | — | **To check (you).** Submitted December 19; the US store lookup still shows 1.4.6. 1.5.3 can't be submitted while 1.5.2 is in review. |
| Screenshots | 2.3.3 | **To check.** The ones in the repo are from 1.5.2; the Arcade screen has changed. |

## Suggested App Privacy answers

App Functionality only, no tracking. "Linked" because it all hangs on one player profile.

| Data | Apple's type |
|---|---|
| Player ID and player name | Identifiers: User ID |
| Friends, requests, blocks, recently played | Contacts (Apple counts a social graph here) |
| Avatar, nicknames for friends, reports | User Content: Other User Content |
| Gender, if kept | Other Data |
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
Safety: offensive names are refused. Report and Block are in "..." next to a player in the lobby and in Friends. Blocked players can't find, ask or join each other. We review reports within 24 hours [only if you commit to it].
Delete: Settings > Delete Profile removes the profile, friends and blocks from our server.
Services: our own server on Cloudflare (rooms, profiles, voice relay), Apple App Attest and Game Center (leaderboards). No ads, analytics or purchases.
```
