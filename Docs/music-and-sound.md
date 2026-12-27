# Stay Low — Music and sound

Source of truth: `StayLow/Game/SoundManager.swift`  
Started from: `StayLow/App/ContentView.swift` (music and deaths), `StayLow/Game/GameScene.swift` (Burst and pickups)

All music and sounds follow **Settings → Music**, which is **off by default**. Other apps' audio keeps playing (ambient session, mixed with others).

## Settings

| Setting | Default | What it changes |
|---------|---------|-----------------|
| Music (switch) | Off | Turns all music and sounds on or off. The sliders show only while it is on |
| Background music (slider) | 50% | Music and death sound volume |
| Pickup music (slider) | 25% | Pickup volume; letting go plays a sample. 0% is silent |

Sliders go from 0% to 100% in steps of 5%. Burst has no slider; the death sounds follow Background music. Saved on the device as `settings.musicVolume.v1` and `settings.pickupVolume.v1`.

## When each one plays

| When | Sound | File | Length | Repeats |
|------|-------|------|--------|---------|
| Everywhere: menus, Pause, Game Over and play | Sketchbook 2024-09-18 | `bgm_menu.m4a` | 54.9 s | Loops |
| Pick up a ring, gem, Magnet or Slowdown | Secret Coin | `sfx_pickup.m4a` | 0.7 s | Once, over the music |
| Burst | Power-up sweep, version 1 | `sfx_burst.m4a` | 1.6 s | Once, over the music |
| Die at the top | Game Over Trumpet | `sfx_death.m4a` | 1.1 s | Once |
| Die at the bottom | Game Over, old school | `sfx_death_bottom.m4a` | 1.6 s | Once |

The music is one continuous track. It only speeds up during a run and its resume countdown; it is back to normal speed on every other screen.

Pickup sound: at most one every 0.06 s, so Magnet or a full bar does not stack into noise. Quick pickups overlap on 4 players used in turn.

## Play music speed

| Rule | Value |
|------|-------|
| Step | **+0.04×** every two levels |
| Maximum | **1.20×**, from level 11 |
| Formula | `min(1 + 0.04 × floor((level − 1) / 2), 1.20)` |
| Level | `floor(bars cleared / 20) + 1` |

| Level | Bars cleared | Speed | One loop lasts |
|-------|--------------|-------|----------------|
| 1–2 | 0–39 | 1× | 54.9 s |
| 3–4 | 40–79 | 1.04× | 52.8 s |
| 5–6 | 80–119 | 1.08× | 50.8 s |
| 7–8 | 120–159 | 1.12× | 49.0 s |
| 9–10 | 160–199 | 1.16× | 47.3 s |
| 11 and up | 200+ | 1.20× | 45.8 s |

- One loop = 54.9 s ÷ speed.
- The music speeds up in a run only. Its pitch is meant to stay the same.
- Speed follows the current level, so a new run is back at 1×. A resumed run keeps its level and speed.

## Fades and timing

| What | Time |
|------|------|
| Music fade-in | 0.6 s |
| Music fade-out on death | 0.15 s |
| Music back after death | 5 s from the moment of death, then a 0.6 s fade-in |

The 5 seconds include the death sound, so the silence after it is 5 − 1.1 = 3.9 s at the top and 5 − 1.6 = 3.4 s at the bottom. Play Again, Resume or Main Menu brings the music back sooner.

## Top or bottom death

The ball's position is measured from the top of the screen, in points.

| Death | Rule |
|-------|------|
| Top | Ball's top edge ≤ 8 |
| Bottom | Ball's bottom edge ≥ screen height − 28 (the saw's tips) |

## Volume

Heard loudness = file loudness + 20 × log10(volume). Loudness is measured with ffmpeg `ebur128`. The table shows the sliders at 100%. Death sounds use the Background music slider. At the defaults: music 50% (−6.0 dB) 0.45, −24.2 LUFS; death 0.5, −21.5 LUFS at the top and −23.9 LUFS at the bottom; pickup 25% (−12.0 dB) 0.25, −32.2 LUFS. Defaults only apply until a slider is moved.

| File | File loudness | Volume | Heard loudness |
|------|---------------|--------|----------------|
| `bgm_menu.m4a` | −17.3 LUFS | 0.9 | −18.2 LUFS |
| `sfx_burst.m4a` | −17.4 LUFS | 1.0 | −17.4 LUFS |
| `sfx_death.m4a` | −15.5 LUFS | 1.0 | −15.5 LUFS |
| `sfx_death_bottom.m4a` | −17.9 LUFS | 1.0 | −17.9 LUFS |
| `sfx_pickup.m4a` | −20.2 LUFS | 1.0 | −20.2 LUFS |

## Files

| File | Size | How it was made |
|------|------|-----------------|
| `bgm_menu.m4a` | 904 KB | OGG → AAC 128 kbps |
| `sfx_pickup.m4a` | 10 KB | FLAC → first 0.7 s of 4.0 s, faded out from 0.35 s, −10 dB, AAC 96 kbps mono |
| `sfx_burst.m4a` | 22 KB | OGG → first 1.6 s of 3.6 s (the rest is silent), 44.1 kHz AAC 128 kbps |
| `sfx_death.m4a` | 16 KB | WAV → AAC 128 kbps |
| `sfx_death_bottom.m4a` | 16 KB | WAV → +3 dB, AAC 64 kbps mono |

Total: about 1.0 MB.

## Sources

All are CC0 1.0: commercial use allowed, credit not required.

| File | Title and author | Link |
|------|------------------|------|
| `bgm_menu.m4a` | Sketchbook 2024-09-18, Abstraction (Tallbeard Studios) | https://tallbeard.itch.io/music-loop-bundle |
| `sfx_pickup.m4a` | Secret Coin, Aeva | https://opengameart.org/content/secret-coin |
| `sfx_burst.m4a` | Power-Up Sound Effects (v1), Spring Spring | https://opengameart.org/content/power-up-sound-effects |
| `sfx_death.m4a` | Game Over Trumpet SFX, 0new4y | https://opengameart.org/content/game-over-trumpet-sfx |
| `sfx_death_bottom.m4a` | Game Over sound, old school, den_yes | https://opengameart.org/content/game-over-soundold-school |
