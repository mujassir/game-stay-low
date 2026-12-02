# Stay Low — Music and sound

Source of truth: `StayLow/Game/SoundManager.swift`  
Started from: `StayLow/App/ContentView.swift` (music and deaths), `StayLow/Game/GameScene.swift` (Burst)

All music and sounds follow **Settings → Music**, which is **off by default**. Other apps' audio keeps playing (ambient session, mixed with others).

## When each one plays

| When | Sound | File | Length | Repeats |
|------|-------|------|--------|---------|
| Menus, How to Play, Pause, Game Over | Sketchbook 2024-09-18 | `bgm_menu.m4a` | 54.9 s | Loops |
| Playing and the resume countdown | OrientalParty | `bgm_game.m4a` | 19.2 s | Loops |
| Burst | Power-up sweep, version 1 | `sfx_burst.m4a` | 1.6 s | Once, over the music |
| Die at the top | Game Over Trumpet | `sfx_death.m4a` | 1.1 s | Once |
| Die at the bottom | Game Over, old school | `sfx_death_bottom.m4a` | 1.6 s | Once |

Each music track continues from where it stopped.

## Play music speed

| Rule | Value |
|------|-------|
| Step | **+0.04×** every two levels |
| Maximum | **1.20×**, from level 11 |
| Formula | `min(1 + 0.04 × floor((level − 1) / 2), 1.20)` |
| Level | `floor(bars cleared / 20) + 1` |

| Level | Bars cleared | Speed | One loop lasts |
|-------|--------------|-------|----------------|
| 1–2 | 0–39 | 1× | 19.2 s |
| 3–4 | 40–79 | 1.04× | 18.5 s |
| 5–6 | 80–119 | 1.08× | 17.8 s |
| 7–8 | 120–159 | 1.12× | 17.1 s |
| 9–10 | 160–199 | 1.16× | 16.5 s |
| 11 and up | 200+ | 1.20× | 16.0 s |

- One loop = 19.19 s ÷ speed.
- Only the play music speeds up. Its pitch is meant to stay the same.
- Speed follows the current level, so a new run is back at 1×. A resumed run keeps its level and speed.

## Fades and timing

| What | Time |
|------|------|
| Crossfade between menu and play music | 0.6 s |
| Music fade-out on death | 0.15 s |
| Music back after death | 5 s from the moment of death, then a 0.6 s fade-in |

The 5 seconds include the death sound, so the silence after it is 5 − 1.1 = 3.9 s at the top and 5 − 1.6 = 3.4 s at the bottom. Play Again, Resume or Main Menu brings the music back sooner.

## Top or bottom death

The ball's position is measured from the top of the screen, in points.

| Death | Rule |
|-------|------|
| Top | Ball's top edge ≤ 8 |
| Bottom | Ball's top edge > screen height + 40 |

## Volume

Heard loudness = file loudness + 20 × log10(volume). Loudness is measured with ffmpeg `ebur128`.

| File | File loudness | Volume | Heard loudness |
|------|---------------|--------|----------------|
| `bgm_menu.m4a` | −17.3 LUFS | 0.9 | −18.2 LUFS |
| `bgm_game.m4a` | −18.7 LUFS | 1.0 (the most possible) | −18.7 LUFS |
| `sfx_burst.m4a` | −17.4 LUFS | 1.0 | −17.4 LUFS |
| `sfx_death.m4a` | −15.5 LUFS | 1.0 | −15.5 LUFS |
| `sfx_death_bottom.m4a` | −17.9 LUFS | 1.0 | −17.9 LUFS |

The two music tracks are 0.5 dB apart.

## Files

| File | Size | How it was made |
|------|------|-----------------|
| `bgm_menu.m4a` | 904 KB | OGG → AAC 128 kbps |
| `bgm_game.m4a` | 310 KB | WAV → AAC 128 kbps |
| `sfx_burst.m4a` | 22 KB | OGG → first 1.6 s of 3.6 s (the rest is silent), 44.1 kHz AAC 128 kbps |
| `sfx_death.m4a` | 16 KB | WAV → AAC 128 kbps |
| `sfx_death_bottom.m4a` | 16 KB | WAV → +3 dB, AAC 64 kbps mono |

Total: about 1.3 MB.

## Sources

All are CC0 1.0: commercial use allowed, credit not required.

| File | Title and author | Link |
|------|------------------|------|
| `bgm_menu.m4a` | Sketchbook 2024-09-18, Abstraction (Tallbeard Studios) | https://tallbeard.itch.io/music-loop-bundle |
| `bgm_game.m4a` | OrientalParty, Cosmo Myzrail Gorynych (CoMiGo) | https://comigo.itch.io/music-loops |
| `sfx_burst.m4a` | Power-Up Sound Effects (v1), Spring Spring | https://opengameart.org/content/power-up-sound-effects |
| `sfx_death.m4a` | Game Over Trumpet SFX, 0new4y | https://opengameart.org/content/game-over-trumpet-sfx |
| `sfx_death_bottom.m4a` | Game Over sound, old school, den_yes | https://opengameart.org/content/game-over-soundold-school |
