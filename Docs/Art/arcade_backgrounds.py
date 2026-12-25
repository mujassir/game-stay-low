#!/usr/bin/env python3
"""Draws the five Arcade backgrounds (#99) for both apps. Run from the repository root:

    python3 Docs/Art/arcade_backgrounds.py

Every drawing is 330 units high. The width follows the screen it is for, and each room is laid
out for that width. Everything is a filled or stroked path, so iPhone's SVG and Android's vector
drawable come from the same shapes.
Both apps are always in their light theme, so there is one version of each.
"""
import json
import math
import os

H = 330
# Width for each kind of screen: phones; iPads (3:4 to 2:3); Android tablets (10:16).
PHONE, IPAD, TABLET = 152, 236, 206


class Room:
    def __init__(self, width):
        self.w, self.wide, self.paths = width, width > 170, []

    def path(self, d, fill=None, stroke=None, sw=0, round=False):
        self.paths.append((d, fill, stroke, sw, round))

    def rect(self, x, y, w, h, fill, r=0):
        r = min(r, w / 2, h / 2)
        if r:
            a = f"a{n(r)} {n(r)} 0 0 1 "
            d = (f"M{n(x + r)} {n(y)}h{n(w - 2 * r)}{a}{n(r)} {n(r)}v{n(h - 2 * r)}{a}{n(-r)} {n(r)}"
                 f"h{n(2 * r - w)}{a}{n(-r)} {n(-r)}v{n(2 * r - h)}{a}{n(r)} {n(-r)}z")
        else:
            d = f"M{n(x)} {n(y)}h{n(w)}v{n(h)}h{n(-w)}z"
        self.path(d, fill)

    def circle(self, x, y, r, fill=None, stroke=None, sw=0):
        self.path(ring(x, y, r), fill, stroke, sw)

    def gear(self, x, y, size, turn, rim, face, hub, hole=None, face_r=15, hub_r=5):
        d = ""
        for i in range(8):
            a = math.radians(turn + 45 * i)
            points = [(-4, -28), (4, -28), (6, -20), (-6, -20)]
            d += "M" + "L".join(f"{n(x + size * (px * math.cos(a) - py * math.sin(a)))} {n(y + size * (px * math.sin(a) + py * math.cos(a)))}" for px, py in points) + "z"
        self.path(d + ring(x, y, 22 * size), rim)
        self.circle(x, y, face_r * size, face)
        self.circle(x, y, hub_r * size, hub)
        if hole:
            self.circle(x, y, 3 * size, hole)


def n(v):
    return f"{v:.2f}".rstrip("0").rstrip(".") if abs(v) >= 0.005 else "0"


def ring(x, y, r):
    return f"M{n(x - r)} {n(y)}a{n(r)} {n(r)} 0 1 1 {n(2 * r)} 0a{n(r)} {n(r)} 0 1 1 {n(-2 * r)} 0z"


def steel_panels(s):
    s.rect(0, 0, s.w, H, "#C9CED6")
    columns = 3 if s.wide else 2
    pitch = (s.w - 4) / columns
    for row in range(5):
        for column in range(columns):
            x, y, w = 4 + column * pitch, -8 + row * 78, pitch - 4
            s.rect(x, y, w, 74, "#DDE1E6", 3)
            s.rect(x + 1, y, w - 2, 5, "#EEF1F4", 2)
            s.rect(x, y + 71, w, 3, "#C3C9D1", 1.5)
            for cx in (x + 6, x + w - 6):
                for cy in (y + 10, y + 65):
                    s.circle(cx, cy, 1.7, "#AEB5BF")
    # Light on some of the panels.
    shines = [(0, 0), (1, 1), (2, 0), (3, 1)] if columns == 2 else [(0, 0), (0, 2), (1, 1), (2, 0), (2, 2), (3, 1)]
    for row, column in shines:
        x, y = 4 + column * pitch, -8 + row * 78
        s.path(f"M{n(x + 5)} {n(y + 52)}l32 -32h9l-41 41z", "#E8EBEF")


def factory_hall(s):
    w, side = s.w, 18 if s.wide else 14
    panes = 6 if s.wide else 4
    if s.w == TABLET:
        panes = 5
    pane = 23
    left = (w - panes * pane) / 2
    right = w - left
    s.rect(0, 0, w, H, "#E3E6EA")
    s.rect(left, 34, right - left, 98, "#F3F6F8")
    grid = "".join(f"M{n(left + i * pane)} 34v98" for i in range(panes + 1))
    grid += "".join(f"M{n(left)} {y}h{n(right - left)}" for y in (34, 58, 83, 108, 132))
    s.path(grid, stroke="#C5CBD3", sw=2)
    s.path(f"M{n(left)} 132H{n(right)}L{n(w)} 252v78H0v-78z", "#EDF0F2")
    s.path(f"M{n(left + pane)} 132h{pane}l-6 198h{n(-left - pane - 9)}z", "#F6F8F9")
    if s.wide:
        s.path(f"M{n(right - 2 * pane)} 132h{pane}l{n(left + pane - 9)} 198h-62z", "#F6F8F9")
    s.rect(0, 0, w, 10, "#C2C8D0")
    s.rect(0, 0, side, H, "#C2C8D0")
    s.rect(w - side, 0, side, H, "#C2C8D0")
    s.rect(3, 0, 3, H, "#D3D8DE")
    s.rect(w - 6, 0, 3, H, "#D3D8DE")
    # Roof truss.
    teeth = round((w - 2 * side) / 42) * 2
    step = (w - 2 * side) / teeth
    s.path(f"M{side} 10" + "".join(f"l{n(step)} {18 if i % 2 == 0 else -18}" for i in range(teeth)), stroke="#B4BBC5", sw=3)
    s.rect(0, 26, w, 5, "#B4BBC5")
    for x in ([w * 0.22, w * 0.5, w * 0.78] if s.wide else [44, 108]):
        s.path(f"M{n(x)} 30v20", stroke="#8A919C", sw=1.5)
        s.path(f"M{n(x - 11)} 60q1 -10 11 -10t11 10z", "#A3AAB4")
        s.path(f"M{n(x - 9)} 60h18l-2 3h-14z", "#FFF4CF")
    s.rect(0, 296, w, 34, "#D5DADF")
    s.path(f"M0 296h{n(w)}", stroke="#BCC3CC", sw=2)


def pipe_room(s):
    w = s.w
    s.rect(0, 0, w, H, "#DADEE3")
    seams = f"M0 82h{w}M0 164h{w}M0 246h{w}"
    for i, share in enumerate((0.33, 0.68, 0.33, 0.68)):
        seams += f"M{n(w * share)} {i * 82}v82"
    s.path(seams, stroke="#CFD4DA", sw=1)

    def pipe(d, shine, width, dark, light, light_width):
        s.path(d, stroke=dark, sw=width)
        s.path(shine, stroke=light, sw=light_width)

    def collar(x, y, along, across, upright):
        s.rect(x - (across if upright else along) / 2, y - (along if upright else across) / 2,
               across if upright else along, along if upright else across, "#9FA7B2", 1)

    r = w - 18
    # Down the left, across, and down the right.
    pipe(f"M18 0v96q0 14 14 14H{r - 14}q14 0 14 14v206", f"M15 0v96q0 17 17 17H{r - 14}q11 0 11 11v206", 13, "#B2B9C3", "#C9CFD7", 3)
    # From the top to the right wall.
    x = 46 if not s.wide else w * 0.36
    pipe(f"M{n(x)} 0v44q0 10 10 10H{w}", f"M{n(x - 2)} 0v44q0 12 12 12H{w}", 9, "#BEC5CD", "#D3D8DE", 2)
    # From the left wall to the floor.
    x2 = 40 if not s.wide else 58
    pipe(f"M0 214h{x2 - 12}q12 0 12 12v104", f"M0 212h{x2 - 12}q14 0 14 14v104", 11, "#B9C0C9", "#CED4DB", 2.5)
    if s.wide:
        x3 = r - 44
        pipe(f"M{w} 196H{x3 + 12}q-12 0 -12 12v122", f"M{w} 194H{x3 + 12}q-14 0 -14 14v122", 9, "#BEC5CD", "#D3D8DE", 2)
        collar(x3, 262, 6, 14, True)
        collar(w * 0.62, 110, 6, 18, False)
        s.path(f"M{r} 170v60", stroke="#B2B9C3", sw=13)
        s.path(f"M{r - 3} 170v60", stroke="#C9CFD7", sw=3)
    collar(18, 61, 6, 18, True)
    collar(69 if not s.wide else w * 0.36, 110, 6, 18, False)
    collar(r, 179, 6, 18, True)
    collar(r, 271, 6, 18, True)
    collar(x2, 289, 6, 16, True)
    collar(100 if not s.wide else w * 0.66, 54, 5, 13, False)
    for gx, gy in ([(w * 0.55, 80), (w * 0.4, 268)] if s.wide else [(84, 76)]):
        s.circle(gx, gy, 10, "#A9B0BA")
        s.circle(gx, gy, 7.8, "#F7F9FA")
        s.path(f"M{n(gx - 5.5)} {n(gy + 2.5)}a6 6 0 1 1 11 0", stroke="#9FA7B2", sw=1)
        s.path(f"M{n(gx)} {n(gy)}l3.5 -4.5", stroke="#C2222B", sw=1.4, round=True)
    for vx, vy in ([(w * 0.17, 158), (w * 0.52, 176)] if s.wide else [(18, 138)]):
        s.circle(vx, vy, 10, stroke="#A9B0BA", sw=3)
        s.path(f"M{n(vx - 10)} {n(vy)}h20M{n(vx)} {n(vy - 10)}v20", stroke="#A9B0BA", sw=2)


def gear_works(s):
    w = s.w
    s.rect(0, 0, w, H, "#E1E5E9")
    if s.wide:
        seams = f"M0 110h{w}M0 220h{w}" + "".join(f"M{n(w * x)} {y}v110" for x, y in ((.33, 0), (.67, 0), (.17, 110), (.5, 110), (.83, 110), (.33, 220), (.67, 220)))
    else:
        seams = "M0 110h152M0 220h152M76 0v110M38 110v110M114 110v110M76 220v110"
    s.path(seams, stroke="#D3D8DE", sw=1.5)
    a, b = ("#C6CCD4", "#D6DBE1", "#B3BAC4"), ("#CFD4DB", "#DDE1E6", "#B9C0C9")
    c = ("#C9CFD7", "#D8DDE2", "#B7BEC8")
    big = [(34, 62, 1.5, 0, a, True), (103, 91, 1.15, 22, b, False), (26, 238, 1.7, 12, c, True), (104, 286, 1.2, 10, b, False)]
    wheel = (128, 174, 1.55)
    if s.wide:
        k = w / IPAD
        big = [(44 * k, 58, 1.6, 0, a, True), (121 * k, 88, 1.25 * k, 22, b, False), (206 * k, 52, 1.35, 8, c, True),
               (36 * k, 232, 1.95, 12, c, True), (132 * k, 283, 1.45 * k, 10, b, False), (222 * k, 300, 1.2, 0, a, False),
               (112 * k, 176, 1.05 * k, 14, b, False)]
        wheel = (196 * k, 178, 1.85 * k)
    for x, y, size, turn, (rim, face, hub), hole in big:
        s.gear(x, y, size, turn, rim, face, hub, "#E1E5E9" if hole else None, 15 if rim != c[0] else 16, 6 if hole else 5)
    x, y, size = wheel
    s.gear(x, y, size, 0, "#CBD1D8", "#D9DEE3", "#B3BAC4", None, 16, 4)
    for dx, dy in ((0, -10), (10, 0), (0, 10), (-10, 0)):
        s.circle(x + dx * size, y + dy * size, 3.5 * size, "#C3C9D1")


def vault(s):
    w, x, y = s.w, s.w / 2, 164
    k = 1.0 if not s.wide else (1.12 if w == IPAD else 1.0)
    s.rect(0, 0, w, H, "#D9DDE2")
    columns = 5 if s.wide else 3
    seams = f"M0 40h{w}M0 290h{w}"
    for i in range(1, columns):
        at = w * i / columns if s.wide else (38, 114)[i - 1]
        seams += f"M{n(at)} 0v40M{n(at)} 290v40"
    s.path(seams, stroke="#C9CFD6", sw=2)
    for r, fill in ((98, "#BEC5CE"), (88, "#D0D5DB"), (72, "#E0E4E8"), (52, "#D6DBE0"), (48, "#E7EAED")):
        s.circle(x, y, r * k, fill)
    bolts = 8 if s.wide else 6
    for i in range(bolts):
        a = 2 * math.pi * i / bolts
        # On a phone the side bolts sit further in, to stay on the screen.
        reach = 80 if s.wide or i % 3 == 0 else 80.5
        dx, dy = math.sin(a) * reach * k, -math.cos(a) * reach * k
        if not s.wide and i % 3:
            dx, dy = math.copysign(57, dx), math.copysign(57, dy)
        s.circle(x + dx, y + dy, 4 * k, "#A9B1BC")
    spokes = ""
    for a in (0, 60, 120):
        dx, dy = 38 * k * math.sin(math.radians(a)), 38 * k * math.cos(math.radians(a))
        spokes += f"M{n(x - dx)} {n(y - dy)}L{n(x + dx)} {n(y + dy)}"
    s.path(spokes, stroke="#B4BBC5", sw=5 * k, round=True)
    s.circle(x, y, 26 * k, stroke="#B4BBC5", sw=5 * k)
    s.circle(x, y, 8 * k, "#C6CCD4", "#B4BBC5", 3 * k)
    s.rect(x - 20, 18, 40, 16, "#B4BBC5", 3)
    for dx, fill in ((-10, "#7DBB7A"), (0, "#E9C45C"), (10, "#DDE1E6")):
        s.circle(x + dx, 26, 3, fill)


ROOMS = {"steel-panels": steel_panels, "factory-hall": factory_hall, "pipe-room": pipe_room, "gear-works": gear_works, "vault": vault}


def shapes(room, width):
    s = Room(width)
    ROOMS[room](s)
    return s.paths


def svg(room, width):
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{H}" viewBox="0 0 {width} {H}">']
    for d, fill, stroke, sw, rounded in shapes(room, width):
        line = f' stroke="{stroke}" stroke-width="{n(sw)}"' + (' stroke-linecap="round"' if rounded else "") if stroke else ""
        out.append(f'<path d="{d}" fill="{fill or "none"}"{line}/>')
    return "\n".join(out + ["</svg>", ""])


def drawable(room, width):
    out = ["<!-- Made by Docs/Art/arcade_backgrounds.py -->",
           f'<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="{width}dp" android:height="{H}dp" '
           f'android:viewportWidth="{width}" android:viewportHeight="{H}">']
    for d, fill, stroke, sw, rounded in shapes(room, width):
        look = f' android:fillColor="{fill}"' if fill else ""
        if stroke:
            look += f' android:strokeColor="{stroke}" android:strokeWidth="{n(sw)}"' + (' android:strokeLineCap="round"' if rounded else "")
        out.append(f'    <path android:pathData="{d}"{look} />')
    return "\n".join(out + ["</vector>", ""])


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


def main():
    assets = "StayLow/Resources/Assets.xcassets/ArcadeBackgrounds"
    info = {"author": "xcode", "version": 1}
    write(f"{assets}/Contents.json", json.dumps({"info": info}, indent=2) + "\n")
    for room in ROOMS:
        for name, width in ((room, PHONE), (f"{room}-ipad", IPAD)):
            folder = f"{assets}/{name}.imageset"
            write(f"{folder}/{name}.svg", svg(room, width))
            write(f"{folder}/Contents.json", json.dumps({
                "images": [{"filename": f"{name}.svg", "idiom": "universal"}],
                "info": info, "properties": {"preserves-vector-representation": True}}, indent=2) + "\n")
        for name, width in ((room, PHONE), (f"{room}-tablet", TABLET)):
            write(f"android-native/app/src/main/res/drawable/arcade_{name.replace('-', '_')}.xml", drawable(room, width))


if __name__ == "__main__":
    main()
