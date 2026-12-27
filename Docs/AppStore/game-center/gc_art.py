"""Game Center art for Stay Low: achievement badges (1024x1024) and challenge cards (3840x2160).
Drawn at 2x and scaled down. Style follows the app icon: purple gradient, lavender bars, glossy orange ball."""
import math, os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FONT = '/System/Library/Fonts/SFNS.ttf'
OUT = sys.argv[1] if len(sys.argv) > 1 else 'out'
os.makedirs(f'{OUT}/achievements', exist_ok=True)
os.makedirs(f'{OUT}/challenges', exist_ok=True)

C = dict(
    sky=(79, 200, 255), lime=(140, 255, 38), gold=(255, 214, 46), flame=(255, 138, 43),
    gem=(203, 130, 255), coral=(255, 84, 104), mint=(70, 238, 196), white=(244, 242, 255), lav=(196, 189, 232),
    bar=(238, 234, 255), barEdge=(140, 120, 210), ink=(16, 12, 44),
)

def font(px, width=130, weight=1000):
    f = ImageFont.truetype(FONT, int(px))
    f.set_variation_by_axes([width, 96, 400, weight])
    return f

def gradient(w, h, top, bottom, glow=None):
    img = Image.new('RGB', (w, h), top)
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        col = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        for x in range(w):
            px[x, y] = col
    if glow:
        cx, cy, r, colr, a = glow
        g = Image.new('L', (w, h), 0)
        ImageDraw.Draw(g).ellipse([cx - r, cy - r, cx + r, cy + r], fill=a)
        g = g.filter(ImageFilter.GaussianBlur(r / 2.2))
        img = Image.composite(Image.new('RGB', (w, h), colr), img, g)
    return img

def fast_gradient(w, h, top, bottom, glow=None):
    col = Image.new('RGB', (1, h))
    for y in range(h):
        t = y / (h - 1)
        col.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    img = col.resize((w, h))
    if glow:
        cx, cy, r, colr, a = glow
        g = Image.new('L', (w, h), 0)
        ImageDraw.Draw(g).ellipse([cx - r, cy - r, cx + r, cy + r], fill=a)
        g = g.filter(ImageFilter.GaussianBlur(r / 2.2))
        img = Image.composite(Image.new('RGB', (w, h), colr), img, g)
    return img

def bar(d, x, y, w, h, alpha_dim=False):
    r = h / 2
    edge = (95, 80, 160) if alpha_dim else C['barEdge']
    face = (120, 108, 170) if alpha_dim else C['bar']
    d.rounded_rectangle([x, y + h * 0.28, x + w, y + h * 1.28], r, fill=edge)
    d.rounded_rectangle([x, y, x + w, y + h], r, fill=face)

def ball(img, cx, cy, r):
    d = ImageDraw.Draw(img)
    d.ellipse([cx - r * 1.07, cy - r * 1.07, cx + r * 1.07, cy + r * 1.07], fill=(122, 60, 10))
    # radial shading: draw concentric circles from dark rim to bright centre offset up-left
    steps = 40
    for i in range(steps):
        t = i / steps
        rr = r * (1 - t)
        ox, oy = -r * 0.18 * t, -r * 0.22 * t
        col = (int(214 + 41 * t), int(104 + 70 * t), int(10 + 40 * t))
        d.ellipse([cx + ox - rr, cy + oy - rr, cx + ox + rr, cy + oy + rr], fill=col)
    hl = Image.new('L', img.size, 0)
    ImageDraw.Draw(hl).ellipse([cx - r * 0.55, cy - r * 0.62, cx - r * 0.12, cy - r * 0.32], fill=235)
    hl = hl.filter(ImageFilter.GaussianBlur(r * 0.05))
    img.paste((255, 246, 230), (0, 0), hl)

def motion(d, cx, top, r, n=3, col=(150, 135, 215)):
    for i, dx in enumerate([-0.55, 0, 0.55][:n]):
        h = r * (1.0 if i == 1 else 0.75)
        x = cx + dx * r
        y0 = top - h - (r * 0.25 if i == 1 else 0)
        d.rounded_rectangle([x - r * 0.07, y0, x + r * 0.07, y0 + h], r * 0.07, fill=col)

def ring(d, cx, cy, r, col=None):
    col = col or C['gold']
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(150, 104, 0))
    d.ellipse([cx - r * 0.93, cy - r * 1.0, cx + r * 0.93, cy + r * 0.86], fill=col)
    d.ellipse([cx - r * 0.5, cy - r * 0.5, cx + r * 0.5, cy + r * 0.5], fill=None, outline=None)

def ring_hole(img, cx, cy, r, bgsample):
    d = ImageDraw.Draw(img)
    d.ellipse([cx - r * 0.48, cy - r * 0.48, cx + r * 0.48, cy + r * 0.48], fill=bgsample)

def crown(d, cx, cy, s, col):
    pts = [(-1, 0.55), (-1, -0.45), (-0.5, 0.05), (0, -0.65), (0.5, 0.05), (1, -0.45), (1, 0.55)]
    d.polygon([(cx + x * s, cy + y * s) for x, y in pts], fill=col)
    for x, y in [(-1, -0.45), (0, -0.65), (1, -0.45)]:
        d.ellipse([cx + x * s - s * 0.13, cy + y * s - s * 0.13, cx + x * s + s * 0.13, cy + y * s + s * 0.13], fill=col)
    d.rounded_rectangle([cx - s, cy + s * 0.66, cx + s, cy + s * 0.86], s * 0.08, fill=col)

def heart(d, cx, cy, s, col):
    d.ellipse([cx - s, cy - s * 0.75, cx, cy + s * 0.25], fill=col)
    d.ellipse([cx, cy - s * 0.75, cx + s, cy + s * 0.25], fill=col)
    d.polygon([(cx - s * 0.97, cy - s * 0.12), (cx + s * 0.97, cy - s * 0.12), (cx, cy + s * 1.0)], fill=col)

def stopwatch(d, cx, cy, s, col, bg):
    d.rounded_rectangle([cx - s * 0.16, cy - s * 1.32, cx + s * 0.16, cy - s * 1.08], s * 0.06, fill=col)
    d.ellipse([cx - s, cy - s, cx + s, cy + s], fill=col)
    d.ellipse([cx - s * 0.8, cy - s * 0.8, cx + s * 0.8, cy + s * 0.8], fill=bg)
    d.pieslice([cx - s * 0.62, cy - s * 0.62, cx + s * 0.62, cy + s * 0.62], -90, 150, fill=col)

def arrow_down(d, cx, cy, s, col):
    d.rounded_rectangle([cx - s * 0.22, cy - s, cx + s * 0.22, cy + s * 0.2], s * 0.1, fill=col)
    d.polygon([(cx - s * 0.7, cy + s * 0.05), (cx + s * 0.7, cy + s * 0.05), (cx, cy + s * 0.95)], fill=col)

def chevrons(d, cx, cy, s, col, n=3):
    for i in range(n):
        y = cy + (i - (n - 1) / 2) * s * 0.62
        a = 255 - i * 0
        w = s * 0.28
        d.line([(cx - s * 0.75, y - s * 0.3), (cx, y + s * 0.2), (cx + s * 0.75, y - s * 0.3)], fill=col, width=int(w), joint='curve')

def text_center(d, xy, txt, f, fill, shadow=None, spacing=0):
    if spacing:
        # manual letter spacing
        widths = [d.textlength(ch, font=f) for ch in txt]
        total = sum(widths) + spacing * (len(txt) - 1)
        x = xy[0] - total / 2
        for ch, w in zip(txt, widths):
            if shadow:
                d.text((x + shadow[0], xy[1] + shadow[1]), ch, font=f, fill=shadow[2], anchor='lm')
            d.text((x, xy[1]), ch, font=f, fill=fill, anchor='lm')
            x += w + spacing
        return
    if shadow:
        d.text((xy[0] + shadow[0], xy[1] + shadow[1]), txt, font=f, fill=shadow[2], anchor='mm')
    d.text(xy, txt, font=f, fill=fill, anchor='mm')

def fit_font(d, txt, maxw, px, **kw):
    while px > 20:
        f = font(px, **kw)
        if d.textlength(txt, font=f) <= maxw:
            return f
        px -= 4
    return font(px, **kw)

# ---------------- achievements ----------------
S = 2048  # drawn at 2x

def motif(img, kind, col, cx, cy, s):
    d = ImageDraw.Draw(img)
    bg = img.getpixel((int(cx), int(cy)))
    if kind == 'survive':
        bar(d, cx - s * 1.1, cy + s * 0.55, s * 2.2, s * 0.32)
        motion(d, cx, cy - s * 0.55, s * 0.55)
        ball(img, cx, cy - s * 0.02, s * 0.55)
    elif kind == 'games':
        for i, (dx, w) in enumerate([(-0.9, 1.3), (-0.2, 1.3), (-1.1, 1.1)]):
            bar(d, cx + dx * s, cy - s * 0.75 + i * s * 0.62, w * s, s * 0.26, alpha_dim=(i != 1))
        ball(img, cx + s * 0.45, cy - s * 0.36, s * 0.3)
    elif kind == 'score':
        crown(d, cx, cy, s * 0.95, col)
    elif kind == 'rings':
        for dx in (-1.05, 0, 1.05):
            ring(d, cx + dx * s, cy, s * 0.46)
            ring_hole(img, cx + dx * s, cy - s * 0.04, s * 0.46, img.getpixel((int(cx + dx * s), int(cy - s * 0.9))))
    elif kind == 'sprint':
        stopwatch(d, cx, cy + s * 0.12, s * 0.9, col, bg)
    elif kind == 'chain':
        chevrons(d, cx, cy, s * 0.95, col)
    elif kind == 'onelife':
        heart(d, cx, cy - s * 0.12, s * 0.95, col)
    elif kind == 'drop':
        arrow_down(d, cx, cy - s * 0.1, s * 0.95, col)

def badge(name, kind, value, label, col, sub_label=None):
    img = fast_gradient(S, S, (52, 40, 122), (16, 11, 48), glow=(S / 2, S * 0.45, S * 0.42, tuple(int(c * 0.35 + 40) for c in col), 150))
    d = ImageDraw.Draw(img)
    # badge rim (Game Center shows achievements in a circle)
    m = S * 0.035
    d.ellipse([m, m, S - m, S - m], outline=col, width=int(S * 0.028))
    d.ellipse([m + S * 0.045, m + S * 0.045, S - m - S * 0.045, S - m - S * 0.045], outline=tuple(int(c * 0.45) for c in col), width=int(S * 0.008))
    motif(img, kind, col, S / 2, S * 0.33, S * 0.17)
    d = ImageDraw.Draw(img)
    f = fit_font(d, value, S * 0.66, int(S * 0.25))
    text_center(d, (S / 2, S * 0.585), value, f, col, shadow=(0, S * 0.012, (12, 8, 34)))
    fl = fit_font(d, label, S * 0.56, int(S * 0.062), width=120, weight=900)
    text_center(d, (S / 2, S * 0.75), label, fl, C['white'], spacing=S * 0.006)
    img.resize((1024, 1024), Image.LANCZOS).save(f'{OUT}/achievements/{name}.png', optimize=True)

ACH = [
    ('staylow_survive_30', 'survive', '30s', 'SURVIVE', C['sky']),
    ('staylow_survive_60', 'survive', '60s', 'SURVIVE', C['sky']),
    ('staylow_survive_120', 'survive', '120s', 'SURVIVE', C['sky']),
    ('staylow_games_10', 'games', '10', 'GAMES', C['lime']),
    ('staylow_games_100', 'games', '100', 'GAMES', C['lime']),
    ('staylow_games_1000', 'games', '1,000', 'GAMES', C['lime']),
    ('staylow_score_100k', 'score', '100K', 'POINTS', C['gold']),
    ('staylow_score_1m', 'score', '1M', 'POINTS', C['gold']),
    ('staylow_rings_500', 'rings', '500', 'RINGS', C['gold']),
    ('staylow_rings_1000', 'rings', '1,000', 'RINGS', C['gold']),
    ('staylow_sprint_25k', 'sprint', '25K', 'IN 60 SECONDS', C['flame']),
    ('staylow_chain_5', 'chain', '×5', 'BARS IN ONE DROP', C['gem']),
    ('staylow_chain_10', 'chain', '×10', 'BARS IN ONE DROP', C['gem']),
    ('staylow_onelife_250k', 'onelife', '250K', 'ONE LIFE', C['coral']),
    ('staylow_drop_3000', 'drop', '3,000', 'ONE LANDING', C['mint']),
    ('staylow_drop_10000', 'drop', '10K', 'ONE LANDING', C['mint']),
]

# ---------------- challenges ----------------
W, H = 7680, 4320  # 2x of 3840x2160

def scene_bars(img, seed_bars):
    d = ImageDraw.Draw(img)
    for x, y, w, dim in seed_bars:
        bar(d, x * W, y * H, w * W, H * 0.045, alpha_dim=dim)

def card(name, title, subtitle, kind, col):
    img = fast_gradient(W, H, (52, 40, 122), (16, 11, 48), glow=(W * 0.3, H * 0.5, H * 0.55, tuple(int(c * 0.3 + 40) for c in col), 140))
    d = ImageDraw.Draw(img)
    # red line at the top and saw hint at the bottom, like the playfield
    d.rectangle([0, 0, W, H * 0.022], fill=(232, 52, 60))
    teeth = 64
    for i in range(teeth):
        x0 = i * W / teeth
        d.polygon([(x0, H), (x0 + W / teeth / 2, H - H * 0.03), (x0 + W / teeth, H)], fill=(120, 108, 170))
    # illustration on the left half
    cx, cy, s = W * 0.25, H * 0.5, H * {'rings': 0.14, 'score': 0.18}.get(kind, 0.2)
    scene_bars(img, [(0.05, 0.2, 0.16, True), (0.17, 0.80, 0.15, True), (0.04, 0.86, 0.10, True)])
    motif(img, kind, col, cx, cy, s)
    d = ImageDraw.Draw(img)
    # text on the right half
    tx = W * 0.665
    words = title.upper().split()
    lines = [title.upper()] if len(title) <= 12 else [' '.join(words[:len(words) // 2 + len(words) % 2]), ' '.join(words[len(words) // 2 + len(words) % 2:])]
    ft = min((fit_font(d, ln, W * 0.5, int(H * 0.17)) for ln in lines), key=lambda f: f.size)
    lh = ft.size * 1.0
    y0 = H * 0.42 - lh * (len(lines) - 1) / 2
    for i, ln in enumerate(lines):
        text_center(d, (tx, y0 + i * lh), ln, ft, col, shadow=(0, H * 0.01, (12, 8, 34)))
    fs = fit_font(d, subtitle, W * 0.5, int(H * 0.055), width=100, weight=700)
    text_center(d, (tx, y0 + (len(lines) - 1) * lh + H * 0.17), subtitle, fs, C['white'])
    fw = font(H * 0.045, width=130, weight=1000)
    text_center(d, (tx, y0 + (len(lines) - 1) * lh + H * 0.29), 'STAY LOW', fw, C['lav'], spacing=H * 0.012)
    img.resize((3840, 2160), Image.LANCZOS).convert('RGB').save(f'{OUT}/challenges/{name}.png', optimize=True)

CH = [
    ('staylow.challenge.highscore', 'High Score Duel', "Beat your friends' best score.", 'score', C['gold']),
    ('staylow.challenge.rings', 'Ring Rush', 'Grab the most rings in one game.', 'rings', C['gold']),
    ('staylow.challenge.survival', 'Last Ball Standing', 'Stay alive the longest.', 'survive', C['sky']),
    ('staylow.challenge.sprint60', '60-Second Sprint', 'Score the most in your first 60 seconds.', 'sprint', C['flame']),
    ('staylow.challenge.chainleap', 'Chain Leap', 'Skip the most bars in one drop, then land.', 'chain', C['gem']),
    ('staylow.challenge.onelife', 'One Life', 'Set a high score without Resume.', 'onelife', C['coral']),
    ('staylow.challenge.biggestdrop', 'Biggest Drop', 'Bank the biggest combo in a single landing.', 'drop', C['mint']),
]

if __name__ == '__main__':
    which = sys.argv[2] if len(sys.argv) > 2 else 'all'
    if which in ('all', 'ach'):
        for a in ACH:
            badge(*a)
    if which in ('all', 'ch'):
        for c in CH:
            card(*c)
    print('done')
