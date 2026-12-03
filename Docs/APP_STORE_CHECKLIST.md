# Stay Low — TestFlight / App Store checklist

## Xcode / signing
- [ ] Open `StayLow.xcodeproj`
- [ ] Target **Stay Low** → Signing & Capabilities → Team: Mujassir Nasir
- [ ] Bundle ID: `com.mujassir.staylow`
- [ ] Capability: **Game Center** enabled (entitlement present)

## App Store Connect
- [ ] Create app **Stay Low** with bundle ID `com.mujassir.staylow`
- [ ] Enable **Game Center** for the app
- [ ] Create leaderboard:
  - ID: `staylow_survival_seconds`
  - Format: Integer
  - Sort: High to low
  - Name: Seconds Survived
- [ ] Create achievements:
  - `staylow_survive_30` — Survive 30 seconds
  - `staylow_survive_60` — Survive 60 seconds
  - `staylow_survive_120` — Survive 120 seconds
- [ ] Upload App Icon 1024×1024
- [ ] Screenshots (iPhone 6.7" / 6.1")
- [ ] Privacy policy URL if required
- [ ] Age rating questionnaire

## Ship path
1. Archive in Xcode (Product → Archive) **or** CLI archive/export (see README)
2. Distribute to TestFlight (internal)
3. Current TestFlight target: **1.2.0 (1)** (1.1.0 (4) on `release/1.1.0`)
4. Verify Game Center auth + leaderboard on a real device
5. Submit for App Review

## Device install (dev)
```bash
xcodegen generate
xcodebuild -scheme StayLow -destination 'id=<DEVICE_UDID>' -allowProvisioningUpdates build
```
Or: connect iPhone → trust computer → Run in Xcode.
