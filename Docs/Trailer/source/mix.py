# Music and sound effects, on the times film.js reports in sfx.json. Usage: python3 mix.py <build folder>
import json, sys
import numpy as np

D, SR, BAR, FRAMES = sys.argv[1], 48000, 240 / 140, 1954
L = int(FRAMES / 60 * SR)
read = lambda n: np.fromfile(f"{D}/{n}.f32", np.float32).reshape(-1, 2)
start = int(8 * BAR * SR)  # the music from its 9th bar, where it gets louder
out = read("bgm_menu")[start:start + L] * 0.95
n = int(0.02 * SR); out[:n] *= np.linspace(0, 1, n)[:, None]
n = int(1.1 * SR); out[-n:] *= (np.linspace(1, 0, n) ** 1.5)[:, None]

def put(clip, t, gain):
    i = int(t * SR); n = min(len(clip), L - i)
    if n > 0: out[i:i + n] += clip[:n] * gain

pickup, burst, last = read("sfx_pickup"), read("sfx_burst"), -1
for t, name in sorted(json.load(open(f"{D}/sfx.json"))):
    if name == "pickup":
        if t - last < 0.06: continue  # as in the app
        last = t; put(pickup, t, 0.55)
    else: put(burst, t, 0.95)
put(burst, 2 * BAR, 0.6); put(burst, 16 * BAR, 0.6)  # the two logo scenes
out.astype(np.float32).tofile(f"{D}/mix.f32")
