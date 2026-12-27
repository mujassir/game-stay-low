# Stay Low trailer

`stay-low-trailer.mp4`: 32 seconds, 1080 × 1920, 60 fps. Levels, Arcade, With friends.

## Make it again

```bash
Docs/Trailer/source/make.sh
```

It replaces the video. On a Mac it needs Google Chrome, Node, ffmpeg, and Python 3 with numpy.

To look at a few moments (in seconds) without making the video:

```bash
Docs/Trailer/source/make.sh --stills 0.8,8,30 ~/Desktop/trailer
```

## Change it

| What | Where |
|---|---|
| Words on the last screen | `ENDING` at the top of `source/film.js` |
| Titles, scenes and their order | `M`, `zones` and `frame` in `source/film.js` |
| Which runs are shown | `C` in `source/film.js` (a seed gives the same run every time) |
| Music and sound levels | `source/mix.py` |

When the Android app is public on Google Play, change `button` and `devices` in `ENDING`.

`source/demo/` is a copy of the browser game from staylow.io, changed for filming. The music, sounds, fonts and icons come from the app and `Docs/home-redesign/icons`.
