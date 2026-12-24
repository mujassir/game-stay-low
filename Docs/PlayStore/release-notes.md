# Stay Low for Android: release notes

One entry for each version uploaded to Google Play, newest first. Every improvement or bug fix is added here in the same commit as its code. The version is `versionName (versionCode)`, and each upload needs a higher version code.

## 1.0.0 (2): submitted December 24, 2026, closed testing

**For testers (Google Play text)**

> Fixed: the game closed when you joined an online game, or when a friend joined yours. Thank you for reporting it!

**Bug fixes**

- **The game closed when an online game started.** Reported by a tester on December 24, 2026, on a Samsung S25.
  - **What happened:** the Android game closed when joining an iPhone player's game, and also when an iPhone player accepted an Android player's invite.
  - **Affected:** every online game with voice chat in 1.0.0 (1) from Google Play. Test builds from Android Studio were fine, so it was missed.
  - **Cause:** making the app smaller for release removed a class (`org.jni_zero.JniZero`) that the voice library needs when it starts.
  - **Fix:** the release build now keeps that class (`app/proguard-rules.pro`).
  - **Checked:** the crash was reproduced on an emulator without the fix. With it, voice starts on Android 10 and on the newest Android, and two emulators finished an online match on a release build. Still to check: Android against iPhone, on real phones.

## 1.0.0 (1): December 24, 2026, closed testing

**For testers (Google Play text)**

> The first Android test of Stay Low. Climb the map of 100 levels, play endless Arcade, or play with friends. Please tell us what doesn't work.

**Known problems**

- The game closes when an online game starts. Fixed in 1.0.0 (2).
