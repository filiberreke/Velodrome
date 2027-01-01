"""Drawings for the evening round of Berlin (venues/berlin_city). Everything is invented here:
no real shops, brands or murals.

python3 make_art.py [folder]      (needs numpy and Pillow; writes to assets/berlin_city)

fronts.png   16 x 16 bays of 128 px, one bay = one window of 3.2 x 3.3 m. Alpha tells the shader
             what gives light: 0 wall, about 0.55 a window that may be lit, 1 always lit.
shops.png    eight shops, each 4, 3 and 2 bays wide; rows of 192 px for a ground floor of 4.3 m.
murals.jpg   twelve paintings, 4 : 1, for the East Side Gallery.
posters.jpg  eight posters, 2 : 3, for the advertising columns and the cinema.
"""
from pathlib import Path
import math, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parents[1] / 'berlin_city'
FONTS = HERE.parents[1] / 'fonts'
rng = np.random.default_rng(1961)
B = 256  # drawn at double size


def font(size, name='Saira-BlackItalic.ttf'): return ImageFont.truetype(str(FONTS / name), int(size))
def rgb(value): return tuple(int(value[i:i + 2], 16) for i in (1, 3, 5))
def mix(a, b, t): return tuple(int(x + (y - x) * t) for x, y in zip(a, b))
def dark(c, k): return tuple(int(max(0, min(255, x * k))) for x in c)


# --- fronts ---------------------------------------------------------------------------------------

art = Image.new('RGB', (16 * B, 16 * B), rgb('#8d8578')); glow = Image.new('L', art.size, 0)
d, g = ImageDraw.Draw(art), ImageDraw.Draw(glow)
MAYBE, ALWAYS = 140, 255


def rect(x, y, w, h, c): d.rectangle([x, y, x + w - 1, y + h - 1], fill=c)
def grain(x, y, w, h, amount=7):
    """Plaster is never even."""
    patch = np.asarray(art.crop((x, y, x + w, y + h))).astype(float)
    big = np.asarray(Image.fromarray(rng.integers(0, 255, (max(2, h // 64), max(2, w // 64)), np.uint8)).resize((w, h), Image.BICUBIC)).astype(float) / 255 - .5
    patch += (rng.normal(0, amount * .5, (h, w)) + big * amount * 2.2)[..., None]
    art.paste(Image.fromarray(np.clip(patch, 0, 255).astype(np.uint8)), (x, y))


def window(x, y, w, h, frame, cross=.30, glass='#d8c79a', arch=False, sill=None):
    """Glass is drawn as if it were lit: the shader makes the dark ones dark."""
    pad = 10
    if arch: d.pieslice([x - pad, y - w // 2 - pad, x + w + pad, y + w // 2 + pad], 180, 360, fill=frame)
    rect(x - pad, y - (0 if arch else pad), w + 2 * pad, h + 2 * pad - (pad if arch else 0), frame)
    tone = rgb(glass)
    if arch:
        d.pieslice([x, y - w // 2, x + w, y + w // 2], 180, 360, fill=tone); g.pieslice([x, y - w // 2, x + w, y + w // 2], 180, 360, fill=MAYBE)
    for i in range(h):  # lighter towards the ceiling lamp
        d.line([x, y + i, x + w - 1, y + i], fill=dark(tone, 1.08 - .34 * i / h))
    g.rectangle([x, y, x + w - 1, y + h - 1], fill=MAYBE)
    r = rng.random()
    if r < .45:  # curtains
        c = [rgb('#e9d8b6'), rgb('#c98f6a'), rgb('#b9b28c'), rgb('#e4c6a4')][rng.integers(4)]
        for a in (x, x + w - w // 5): d.polygon([(a, y), (a + w // 5, y), (a + w // 5 - (8 if a == x else 0), y + h), (a + (8 if a != x else 0), y + h)], fill=c)
    elif r < .62:  # a plant and a lamp
        d.ellipse([x + w * .55, y + h * .18, x + w * .78, y + h * .32], fill=rgb('#fff3cf')); d.line([x + w * .66, y, x + w * .66, y + h * .2], fill=rgb('#6b5636'), width=5)
        for k in range(7): d.line([x + w * .25, y + h, x + w * (.25 + .22 * math.sin(k - 3)), y + h * (.62 + .05 * abs(k - 3))], fill=rgb('#4c6b3a'), width=8)
    for a, b, c, e in ((x + w // 2 - 5, y - (w // 2 if arch else 0), 10, h + (w // 2 if arch else 0)), (x, y + int(h * cross) - 4, w, 9)):
        rect(a, b, c, e, frame); g.rectangle([a, b, a + c - 1, b + e - 1], fill=0)
    if sill: rect(x - 22, y + h + pad, w + 44, 14, sill)


def altbau(cx, cy, wall, trim, balcony=False, plain=False):
    x0, y0 = cx * B, cy * B; rect(x0, y0, 4 * B, 4 * B, wall)
    for f in range(4):
        y = y0 + f * B
        if not plain:
            for k in range(0, B, 32): d.line([x0, y + k, x0 + 4 * B, y + k], fill=dark(wall, .93), width=2)
            rect(x0, y + B - 20, 4 * B, 12, trim); rect(x0, y + B - 8, 4 * B, 8, dark(trim, .7))
        for b in range(4):
            x = x0 + b * B
            if not plain:
                if f % 2 == 0: d.polygon([(x + 48, y + 40), (x + B - 48, y + 40), (x + B // 2, y + 10)], fill=trim); rect(x + 44, y + 38, B - 88, 10, dark(trim, .8))
                else: rect(x + 48, y + 26, B - 96, 16, trim); rect(x + 48, y + 42, B - 96, 5, dark(trim, .66))
            window(x + 78, y + 60, 100, 146, mix(trim, (255, 255, 255), .3), sill=dark(trim, .85))
    grain(x0, y0, 4 * B, 4 * B, 7 if not plain else 13)
    if balcony:
        for f in range(4):
            for b in (0, 3) if f % 2 else (0, 1, 2, 3):
                x, y = x0 + b * B, y0 + f * B; rect(x + 26, y + 208, B - 52, 16, dark(trim, .62))
                for k in range(15): d.line([x + 32 + k * 14, y + 150, x + 32 + k * 14, y + 208], fill=rgb('#2b2c30'), width=4)
                rect(x + 26, y + 146, B - 52, 7, rgb('#2b2c30'))
                if rng.random() < .6:
                    for k in range(6): d.ellipse([x + 40 + k * 28, y + 130 + rng.integers(0, 8), x + 66 + k * 28, y + 156], fill=[rgb('#4d6b39'), rgb('#b5473a'), rgb('#d58aa0')][rng.integers(3)])


altbau(0, 0, rgb('#c9b48a'), rgb('#e9dfc6'))
altbau(4, 0, rgb('#b98a5c'), rgb('#ead9b4'), balcony=True)
altbau(8, 0, rgb('#8d8a80'), rgb('#a8a496'), plain=True)
# Karl-Marx-Allee: tiles from Meissen, cornices, tall windows.
x0 = 12 * B; rect(x0, 0, 4 * B, 4 * B, rgb('#d9cfb4'))
for k in range(0, 4 * B, 24): d.line([x0, k, x0 + 4 * B, k], fill=rgb('#c4b998'), width=2); d.line([x0 + k, 0, x0 + k, 4 * B], fill=rgb('#c8bd9d'), width=2)
grain(x0, 0, 4 * B, 4 * B, 5)
for f in range(4):
    if f % 2 == 1: rect(x0, f * B + B - 26, 4 * B, 18, rgb('#efe6cd')); rect(x0, f * B + B - 8, 4 * B, 8, rgb('#a4977a'))
    for b in range(4):
        x, y = x0 + b * B, f * B; rect(x + 56, y + 24, B - 112, 216 if f % 2 == 0 else 200, rgb('#efe6cd'))
        window(x + 80, y + 50, 96, 160, rgb('#8c7f64'), cross=.26)
        if f == 1: d.polygon([(x + 128, y + 4), (x + 150, y + 22), (x + 128, y + 40), (x + 106, y + 22)], fill=rgb('#b07a4a'))
# Slabs of concrete.
rect(0, 4 * B, 4 * B, 4 * B, rgb('#a9a79d')); grain(0, 4 * B, 4 * B, 4 * B, 12)
for f in range(4):
    for b in range(4):
        x, y = b * B, (4 + f) * B; rect(x + 6, y + 200, B - 12, 50, [rgb('#c26a3c'), rgb('#d8d3c2'), rgb('#6f93a4'), rgb('#d8d3c2')][(f + b) % 4]); window(x + 52, y + 44, 152, 134, rgb('#e6e2d6'), cross=.99)
    rect(0, (4 + f) * B - 3, 4 * B, 6, rgb('#5f5e58'))
for b in range(5): rect(b * B - 3, 4 * B, 6, 4 * B, rgb('#5f5e58'))
# Glass and steel of Potsdamer Platz.
x0, y0 = 4 * B, 4 * B; rect(x0, y0, 4 * B, 4 * B, rgb('#46586a'))
for f in range(4):
    for b in range(4):
        for h in range(2):
            x, y = x0 + b * B + h * 128, y0 + f * B; tone = [rgb('#cfd8d2'), rgb('#e6dfc4'), rgb('#bfd0dc')][rng.integers(3)]
            for i in range(214): d.line([x + 7, y + 18 + i, x + 121, y + 18 + i], fill=dark(tone, 1.0 - .4 * i / 214))
            g.rectangle([x + 7, y + 18, x + 121, y + 232], fill=MAYBE)
            for k in range(3): d.rectangle([x + 14 + k * 36, y + 24, x + 38 + k * 36, y + 30], fill=rgb('#ffffff'))
            if rng.random() < .5: d.rectangle([x + 20, y + 170, x + 84, y + 232], fill=rgb('#6a7078')); d.ellipse([x + 40, y + 140, x + 64, y + 170], fill=rgb('#53483f'))
    rect(x0, y0 + f * B + 236, 4 * B, 20, rgb('#26323d'))
# Bricks of the old industry.
x0, y0 = 8 * B, 4 * B; rect(x0, y0, 4 * B, 4 * B, rgb('#7e4534'))
for r in range(4 * B // 16):
    for c in range(-1, 4 * B // 40 + 1):
        a = x0 + c * 40 + (20 if r % 2 else 0)
        if x0 < a + 37 and a + 1 < x0 + 4 * B - 1: d.rectangle([max(x0, a + 1), y0 + r * 16 + 1, min(x0 + 4 * B - 1, a + 37), y0 + r * 16 + 13], fill=dark(rgb('#8a4a37'), rng.uniform(.8, 1.18)))
for f in range(4):
    for b in range(4):
        x, y = x0 + b * B, y0 + f * B; window(x + 60, y + 92, 136, 128, rgb('#3a3230'), arch=True, glass='#b9c4c8')
        for k in range(1, 4): rect(x + 60 + k * 34 - 3, y + 92, 6, 128, rgb('#3a3230')); rect(x + 60, y + 92 + k * 32, 136, 6, rgb('#3a3230'))
# A hotel: a grid of light stone.
x0, y0 = 12 * B, 4 * B; rect(x0, y0, 4 * B, 4 * B, rgb('#c9c0ae')); grain(x0, y0, 4 * B, 4 * B, 5)
for f in range(4):
    for b in range(4): window(x0 + b * B + 46, y0 + f * B + 38, 164, 180, rgb('#6d675c'), cross=.02, glass='#e6cf9c')

# Rows 8 and 9 are free: the shops have a sheet of their own.
# Doors and stairs: ground floors where people live. Row 10: old houses, then the arcade of the Allee.
rect(0, 10 * B, 8 * B, B, rgb('#a3937a')); grain(0, 10 * B, 8 * B, B, 9)
for k in range(0, B, 42): d.line([0, 10 * B + k, 8 * B, 10 * B + k], fill=rgb('#7f7260'), width=4)
for b in range(8):
    x, y = b * B, 10 * B
    if b % 4 == 1:
        d.pieslice([x + 40, y + 20, x + 216, y + 180], 180, 360, fill=rgb('#e0d5bb')); rect(x + 40, y + 100, 176, 156, rgb('#e0d5bb'))
        d.pieslice([x + 58, y + 38, x + 198, y + 170], 180, 360, fill=rgb('#ffdf9a')); g.pieslice([x + 58, y + 38, x + 198, y + 170], 180, 360, fill=ALWAYS)
        rect(x + 58, y + 104, 140, 152, rgb('#4c3323')); g.rectangle([x + 58, y + 104, x + 198, y + 255], fill=0); rect(x + 124, y + 104, 8, 152, rgb('#2a1b12'))
        for a in (72, 140): rect(x + a, y + 122, 46, 50, rgb('#6b4a32')); rect(x + a, y + 186, 46, 56, rgb('#6b4a32'))
    else: window(x + 72, y + 70, 112, 134, rgb('#ddd2b8'), sill=rgb('#c8bca0'))
rect(8 * B, 10 * B, 8 * B, B, rgb('#cfc4a6')); grain(8 * B, 10 * B, 8 * B, B, 5)
for b in range(8):
    x, y = (8 + b) * B, 10 * B; rect(x + 22, y + 26, B - 44, B - 26, rgb('#efe6cd')); tone = rgb('#ffdf9c') if b % 2 else rgb('#e8efe4')
    for j in range(206): d.line([x + 36, y + 42 + j, x + B - 37, y + 42 + j], fill=dark(tone, 1.0 - .3 * j / 206))
    g.rectangle([x + 36, y + 42, x + B - 37, y + 247], fill=ALWAYS); rect(x + 124, y + 42, 8, 206, rgb('#7d7055')); rect(x + 36, y + 96, B - 72, 7, rgb('#7d7055'))
    for q in range(4): d.rectangle([x + 46 + q * 44, y + 190 - q % 2 * 20, x + 78 + q * 44, y + 247], fill=[rgb('#8c2f2a'), rgb('#33506a'), rgb('#c79a3c'), rgb('#51683f')][(b + q) % 4])
# Row 11: shutters with paint on them, and the door of a club.
rect(0, 11 * B, 16 * B, B, rgb('#5a5650')); grain(0, 11 * B, 16 * B, B, 12)
for i in range(8):
    x, y = i * 2 * B, 11 * B; c = rgb(('#7c8a90', '#6f6a62', '#4f6b5c', '#87705a')[i % 4]); rect(x + 24, y + 30, 2 * B - 48, B - 30, c)
    for k in range(0, B - 30, 12): d.line([x + 24, y + 30 + k, x + 2 * B - 24, y + 30 + k], fill=dark(c, .78), width=3)
    word = ('KETTE RECHTS', 'HOW!', 'ALLEZ', 'BÄRLIN', '53 x 11', 'PLATT?', 'DERNY ♥', 'WINDSCHATTEN')[i]; paint = [rgb(v) for v in ('#e8478b', '#f2c12e', '#3fb6d8', '#7ad04a')][i % 4]
    size = 104
    while font(size).getlength(word) > 2 * B - 80: size -= 3
    for o, tone in ((7, rgb('#16171a')), (0, paint)): d.text((x + B + o, y + 150 + o), word.replace('♥', '+'), font=font(size), fill=tone, anchor='mm')

# The S-Bahn viaduct: an arch with a bar in it, one with a shutter, one with a workshop; and bare brick.
for i in range(4):
    x, y = i * 4 * B, 12 * B; rect(x, y, 4 * B, 4 * B, rgb('#7b4331'))
    for r in range(4 * B // 16):
        for c in range(-1, 4 * B // 40 + 1):
            a = x + c * 40 + (20 if r % 2 else 0)
            if a + 37 > x and a + 1 < x + 4 * B - 1: d.rectangle([max(x, a + 1), y + r * 16 + 1, min(x + 4 * B - 1, a + 37), y + r * 16 + 13], fill=dark(rgb('#8c4c38'), rng.uniform(.78, 1.2)))
    rect(x, y, 4 * B, 40, rgb('#a59a86')); rect(x, y + 40, 4 * B, 10, rgb('#5a4a3e'))
    if i == 3: continue
    box = [x + 112, y + 200, x + 4 * B - 112, y + 1000]
    d.pieslice([box[0] - 34, box[1] - 34, box[2] + 34, box[3] + 34], 180, 360, fill=rgb('#a4604a')); rect(box[0] - 34, y + 600, box[2] - box[0] + 68, 424, rgb('#a4604a'))
    inside = [rgb('#ffd28a'), rgb('#59636a'), rgb('#e9efe6')][i]
    d.pieslice(box, 180, 360, fill=inside); rect(box[0], y + 600, box[2] - box[0], 424, inside)
    if i != 1: g.pieslice(box, 180, 360, fill=ALWAYS); g.rectangle([box[0], y + 600, box[2], y + 1023], fill=ALWAYS)
    if i == 0:  # bar "Zum Hinterrad"
        rect(box[0], y + 470, box[2] - box[0], 96, rgb('#7a1f22')); d.text((x + 2 * B, y + 518), 'ZUM HINTERRAD', font=font(84), fill=rgb('#ffe9b8'), anchor='mm')
        for k in range(6): d.ellipse([box[0] + 60 + k * 120, y + 590, box[0] + 110 + k * 120, y + 640], fill=rgb('#fff6da')); d.line([box[0] + 85 + k * 120, y + 566, box[0] + 85 + k * 120, y + 592], fill=rgb('#3a2a1e'), width=5)
        for k in range(8): a = box[0] + 50 + k * 92; d.ellipse([a, y + 760, a + 56, y + 820], fill=rgb('#5b3c2a')); d.rounded_rectangle([a - 14, y + 816, a + 70, y + 1024], 26, fill=[rgb(v) for v in ('#33475e', '#7d2f2c', '#3d5a43', '#2a2c30')][k % 4])
        rect(box[0], y + 930, box[2] - box[0], 94, rgb('#5a3820')); g.rectangle([box[0], y + 930, box[2], y + 1023], fill=0)
    elif i == 1:
        for k in range(210, 1024, 22): w = math.sqrt(max(0, 1 - ((600 - k) / 400) ** 2)) * 400 if k < 600 else 400; d.line([x + 512 - w, y + k, x + 512 + w, y + k], fill=rgb('#444c52'), width=4)
        d.text((x + 520, y + 708), 'KETTE', font=font(190), fill=rgb('#15161a'), anchor='mm'); d.text((x + 512, y + 700), 'KETTE', font=font(190), fill=rgb('#e8478b'), anchor='mm'); d.text((x + 512, y + 866), 'RECHTS!', font=font(150), fill=rgb('#f2c12e'), anchor='mm')
    else:  # a bicycle workshop
        for k in range(5): a = box[0] + 40 + k * 154; d.ellipse([a, y + 640, a + 130, y + 770], outline=rgb('#30343a'), width=9); d.ellipse([a + 58, y + 698, a + 72, y + 712], fill=rgb('#30343a'))
        rect(box[0], y + 820, box[2] - box[0], 22, rgb('#8a6a42')); d.rounded_rectangle([x + 420, y + 860, x + 610, y + 1024], 20, fill=rgb('#2f5a86')); d.ellipse([x + 470, y + 780, x + 560, y + 870], fill=rgb('#c99a74'))
        rect(box[0], y + 470, box[2] - box[0], 90, rgb('#23262a')); d.text((x + 2 * B, y + 515), 'SPEICHE 36', font=font(84), fill=rgb('#cedc28'), anchor='mm')

size = (2048, 2048)
sheet = np.dstack([np.asarray(art.resize(size, Image.LANCZOS)), np.asarray(glow.resize(size, Image.LANCZOS))])
OUT.mkdir(parents=True, exist_ok=True); Image.fromarray(sheet, 'RGBA').save(OUT / 'fronts.png', optimize=True)


# --- shops ----------------------------------------------------------------------------------------------
# A house is 4 to 7 bays wide, so a shop is 4, 3 or 2: never cut off, each width is drawn on its own.
# The board above the window has room for two lines, or three in a narrow shop.

TALL = 384  # Of a ground floor, at double size.
BOARD = 158  # Of which the board.
DICE = np.random.default_rng(1989)
SHOPS = [('SPÄTI', '#c8302c', '#ffe27a'), ('ZUM LETZTEN GANG', '#2d4a34', '#f3dca0'), ('BÄCKEREI SCHRIPPE', '#d79a3c', '#4a2c1a'), ('APOTHEKE AM BERG', '#f2f2ec', '#c8202c'),
         ('BUCH & BLATT', '#29455f', '#f2ead4'), ('KETTENRIEMEN- DÖNER', '#e2b32a', '#a01f1c'), ('RAD & TAT', '#1a1b1d', '#cedc28'), ('KAMM RIN', '#c75a86', '#ffffff')]
SHOP_AT = {4: lambda i: (i % 4 * 4, i // 4), 3: lambda i: (i % 5 * 3, 2 + i // 5), 2: lambda i: (9 + i * 2, 3) if i < 3 else ((i - 3) * 2, 4)}  # width: shop -> bay, row; see _shop() in berlin_city_world.gd


def lines_of(words, most):
    """Every way to spread the words over at most so many lines."""
    if len(words) == 1 or most == 1: return [[' '.join(words)]]
    return [[' '.join(words)]] + [[' '.join(words[:k])] + rest for k in range(1, len(words)) for rest in lines_of(words[k:], most - 1)]


def name_board(q, x, y, wide, high, name, ink):
    """The name as large as it goes: on one line, on two, or on three. Dots on a capital need room of their own."""
    dots = lambda line: .17 if set(line) & set('ÄÖÜ') else 0
    best = (0, 0, [])
    for lines in lines_of(name.split(' '), 3):
        lines = [line.replace('- ', '-') for line in lines]; size = 104
        tall = .70 * len(lines) + .12 * (len(lines) - 1) + sum(map(dots, lines)) + .16
        while size > 20 and (max(font(size).getlength(line) for line in lines) > wide or tall * size > high): size -= 1
        if (size, -max(font(size).getlength(line) for line in lines)) > best[:2]: best = (size, -max(font(size).getlength(line) for line in lines), lines)
    size, _, lines = best; foot = y + (high - size * (.70 * len(lines) + .12 * (len(lines) - 1) + sum(map(dots, lines)))) / 2
    for line in lines:
        foot += (.70 + dots(line)) * size; q.text((x + wide / 2, foot), line, font=font(size), fill=rgb(ink), anchor='ms'); foot += .12 * size
    return size, lines


def shop_window(q, g, x, y, w, h, i, name):
    q.rectangle([x - 8, y - 8, x + w + 8, y + h + 8], fill=rgb('#2f2a26')); tone = [rgb('#ffe6b0'), rgb('#ffd894'), rgb('#ffeccb'), rgb('#eaf4ee')][i % 4]
    for j in range(h): q.line([x, y + j, x + w, y + j], fill=dark(tone, 1.0 - .28 * j / h))
    g.rectangle([x, y, x + w, y + h], fill=ALWAYS)
    for r in range(3):
        shelf = y + h * (r + 1) // 3 - 6; q.rectangle([x, shelf, x + w, shelf + 5], fill=rgb('#8a6a42')); p = x + 8
        while p < x + w - 34:
            t, k = int(DICE.integers(12, 26)), int(DICE.integers(22, 42)); c = [rgb(v) for v in ('#c8302c', '#2f6db0', '#3f8a4e', '#e3b52e', '#f2efe4', '#7a4a8c', '#d2762c')][DICE.integers(7)]
            if name == 'RAD & TAT': t = 40; q.ellipse([p, shelf - 41, p + t, shelf - 1], outline=rgb('#22252a'), width=5)
            elif name.startswith('BÄCK'): t = 28; q.ellipse([p, shelf - 19, p + t, shelf], fill=dark(rgb('#c98a3e'), DICE.uniform(.85, 1.15)))
            else: q.rectangle([p, shelf - k, p + t, shelf - 1], fill=c)
            p += t + 6


shops = Image.new('RGB', (16 * B, 5 * TALL + 128), rgb('#4b443b')); shine = Image.new('L', shops.size, 0); d, g = ImageDraw.Draw(shops), ImageDraw.Draw(shine)
for bays in (4, 3, 2):
    for i, (name, back, ink) in enumerate(SHOPS):
        column, row = SHOP_AT[bays](i); x, y, wide = column * B, row * TALL, bays * B
        d.rectangle([x + 10, y + 8, x + wide - 11, y + BOARD], fill=rgb(back)); g.rectangle([x + 10, y + 8, x + wide - 11, y + BOARD], fill=ALWAYS)
        d.rectangle([x + 10, y + BOARD, x + wide - 11, y + BOARD + 7], fill=dark(rgb(back), .55))
        size, lines = name_board(d, x + 40, y + 10, wide - 80, BOARD - 12, name, ink); print(bays, size, lines)
        top, low = y + BOARD + 26, y + TALL - 34; door = (x + wide // 2 - 82) if bays == 4 else (x + wide - 196) if i % 2 else x + 32
        for a, e in ((x + 30, door - 26), (door + 190, x + wide - 30)):
            if e - a > 90: shop_window(d, g, a, top, e - a, low - top, i, name)
        d.rectangle([door - 10, top - 8, door + 174, y + TALL], fill=rgb('#2f2a26')); d.rectangle([door + 6, top + 6, door + 158, y + TALL - 14], fill=rgb('#ffe2a4')); g.rectangle([door + 6, top + 6, door + 158, y + TALL - 14], fill=ALWAYS)
        d.rectangle([door + 77, top + 6, door + 87, y + TALL - 14], fill=rgb('#2f2a26')); g.rectangle([door + 77, top + 6, door + 87, y + TALL - 14], fill=0)
        if name == 'SPÄTI':  # Crates of empties outside.
            a, e = (door + 200, x + wide - 90) if door < x + 60 else (x + 34, door - 90)
            for k in range(max(0, int(e - a) // 62 + 1)): q = [a + k * 62, y + TALL - 58, a + k * 62 + 56, y + TALL - 2]; d.rectangle(q, fill=dark(rgb('#a8432f'), DICE.uniform(.8, 1.2))); g.rectangle(q, fill=0)
size = (2048, 1024); sheet = np.dstack([np.asarray(shops.resize(size, Image.LANCZOS)), np.asarray(shine.resize(size, Image.LANCZOS))])
Image.fromarray(sheet, 'RGBA').save(OUT / 'shops.png', optimize=True)


# --- paintings on the Wall ------------------------------------------------------------------------------

W, H = 2048, 512
def canvas(c): im = Image.new('RGB', (W, H), rgb(c)); return im, ImageDraw.Draw(im)


def cyclist(q, x, y, s, jersey, skin='#e8b48c', bike='#17181b', lean=0.0, helmet=None):
    """A racing cyclist in profile, riding to the right; (x, y) = bottom bracket on scale s."""
    P = lambda a, b: (x + (a + lean * -b) * s, y + b * s); w = max(2, int(.055 * s))
    for a in (-.52, .56):
        q.ellipse([*P(a - .34, -.22), *P(a + .34, .46)], outline=rgb(bike), width=w)
        for k in range(8): q.line([P(a, .12), P(a + .32 * math.cos(k * math.pi / 4), .12 + .32 * math.sin(k * math.pi / 4))], fill=rgb(bike), width=max(1, w // 4))
    for a, b in (((-.52, .12), (0, .1)), ((0, .1), (-.18, -.46)), ((-.18, -.46), (-.52, .12)), ((0, .1), (.42, -.42)), ((-.16, -.40), (.40, -.46)), ((.42, -.46), (.56, .12)), ((.42, -.46), (.60, -.52)), ((.60, -.52), (.62, -.36))): q.line([P(*a), P(*b)], fill=rgb(bike), width=w)
    for hip, knee, foot in (((-.16, -.56), (.20, -.30), (.02, .26)), ((-.16, -.56), (.14, -.20), (-.10, .02))):
        q.line([P(*hip), P(*knee)], fill=rgb('#1c1d20'), width=int(.17 * s)); q.line([P(*knee), P(*foot)], fill=rgb(skin), width=int(.10 * s)); q.ellipse([P(knee[0] - .07, 0)[0], P(0, knee[1] - .07)[1], P(knee[0] + .07, 0)[0], P(0, knee[1] + .07)[1]], fill=rgb(skin))
        q.line([P(foot[0] - .05, foot[1] + .03), P(foot[0] + .14, foot[1] + .05)], fill=rgb('#f4f4f0'), width=int(.08 * s))
    q.polygon([P(-.28, -.56), P(-.22, -.74), P(.18, -1.02), P(.34, -.94), P(.24, -.76), P(-.04, -.50)], fill=rgb(jersey))
    q.line([P(.22, -.90), P(.36, -.62)], fill=rgb(jersey), width=int(.13 * s)); q.line([P(.36, -.62), P(.60, -.50)], fill=rgb(skin), width=int(.09 * s))
    q.ellipse([*P(.24, -1.24), *P(.50, -.98)], fill=rgb(skin)); q.pieslice([*P(.18, -1.32), *P(.54, -1.00)], 165, 360, fill=rgb(helmet or jersey)); q.line([P(.40, -1.10), P(.50, -1.11)], fill=rgb('#15161a'), width=max(2, w // 2))


def heart(q, x, y, s, c):
    pts = [(x + s * 16 * math.sin(t) ** 3 / 17, y - s * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) / 17) for t in np.linspace(0, math.tau, 60)]; q.polygon(pts, fill=rgb(c))


def rays(q, x, y, a, b, n=28):
    for k in range(n): t0, t1 = math.tau * k / n, math.tau * (k + 1) / n; q.polygon([(x, y), (x + 3000 * math.cos(t0), y + 3000 * math.sin(t0)), (x + 3000 * math.cos(t1), y + 3000 * math.sin(t1))], fill=rgb(a if k % 2 else b))


def letter(q, x, y, text, size, c, edge=None, o=9, anchor='mm'):
    if edge: q.text((x + o, y + o), text, font=font(size), fill=rgb(edge), anchor=anchor)
    q.text((x, y), text, font=font(size), fill=rgb(c), anchor=anchor)


def bear(q, x, y, s, fur='#7a4a2c', face='#c99a6a'):
    """Head of a friendly bear, seen from the front."""
    e = lambda a, b, r, r2, c: q.ellipse([x + (a - r) * s, y + (b - r2) * s, x + (a + r) * s, y + (b + r2) * s], fill=rgb(c))
    for a in (-.62, .62): e(a, -.62, .26, .26, fur); e(a, -.62, .14, .14, face)
    e(0, 0, .86, .80, fur); e(0, .30, .44, .36, face); e(0, .12, .17, .12, '#191512')
    for a in (-.34, .34): e(a, -.16, .11, .12, '#191512'); e(a + .03, -.20, .035, .035, '#ffffff')
    q.arc([x - .24 * s, y + .14 * s, x + .24 * s, y + .52 * s], 20, 160, fill=rgb('#191512'), width=max(3, int(.05 * s)))


def tower(q, x, y, h, c='#e9edf0', ball='#c9d2da'):
    q.polygon([(x - h * .035, y), (x + h * .035, y), (x + h * .010, y - h * .62), (x - h * .010, y - h * .62)], fill=rgb(c)); q.ellipse([x - h * .065, y - h * .72, x + h * .065, y - h * .59], fill=rgb(ball))
    for k in range(9): q.line([(x - .006 * h, y - h * (.72 + k * .031)), (x + .006 * h, y - h * (.72 + k * .031))], fill=rgb('#d23a32' if k % 2 else '#ffffff'), width=max(3, int(h * .026)))


M = []
im, q = canvas('#f6b52e'); rays(q, 380, 620, '#f6b52e', '#f08a24'); [cyclist(q, 420 + i * 360, 330 + (i % 2) * 14, 235, c, s) for i, (c, s) in enumerate((('#d62031', '#e8b48c'), ('#1f5fc4', '#8a5a3c'), ('#f4f4ee', '#e8b48c'), ('#2f8f5b', '#c08a62'), ('#17181b', '#f0c4a0')))]; M.append(im)
im, q = canvas('#143a6b'); q.rectangle([0, 0, W, H], fill=rgb('#143a6b')); [q.ellipse([a, b, a + r, b + r], fill=rgb('#ffe9a8')) for a, b, r in zip(rng.integers(0, W, 70), rng.integers(0, 300, 70), rng.integers(3, 9, 70))]; [tower(q, 300 + k * 480, 520, 480 + (k % 2) * 40) for k in range(4)]
for k in range(3): cyclist(q, 560 + k * 480, 400, 150, ('#e8478b', '#f2c12e', '#3fb6d8')[k]); M.append(im) if k == 2 else None
im, q = canvas('#e8478b'); letter(q, W / 2, 262, 'KETTE RECHTS!', 252, '#ffffff', '#6b1440', 16)
for k in range(64):
    a = k * 32 + 8; q.rounded_rectangle([a, 14 + (k % 2) * 6, a + 26, 44 + (k % 2) * 6], 9, outline=rgb('#2a2c30'), width=7); q.rounded_rectangle([a, 466 - (k % 2) * 6, a + 26, 496 - (k % 2) * 6], 9, outline=rgb('#2a2c30'), width=7)
M.append(im)
im, q = canvas('#58b6a4'); rays(q, 1024, 300, '#58b6a4', '#6cc8b4', 40); bear(q, 1024, 270, 210); bear(q, 420, 300, 150, '#3b3f46', '#9aa3ab'); bear(q, 1630, 300, 150, '#e6e2d8', '#f6d9c4'); letter(q, 720, 440, 'BÄR', 130, '#ffffff', '#1c5a4e'); letter(q, 1330, 440, 'LIN', 130, '#ffffff', '#1c5a4e'); M.append(im)
im, q = canvas('#20242b')  # Two hands and a bottle through a crack.
q.polygon([(1030, 0), (960, 90), (1050, 170), (970, 280), (1060, 380), (1000, 512), (1110, 512), (1160, 390), (1080, 280), (1160, 170), (1080, 80), (1140, 0)], fill=rgb('#ffd76a'))
for side, c in ((-1, '#e8b48c'), (1, '#8a5a3c')):
    base = 1050 + side * 1000; q.polygon([(base, 210), (base, 330), (1050 + side * 210, 300), (1050 + side * 210, 220)], fill=rgb(c)); q.rounded_rectangle(sorted([1050 + side * 330, 1050 + side * 60])[:1] + [196] + sorted([1050 + side * 330, 1050 + side * 60])[1:] + [320], 50, fill=rgb(c)); q.polygon([(base, 200), (base, 340), (1050 + side * 520, 322), (1050 + side * 520, 208)], fill=rgb('#d62031' if side < 0 else '#1f5fc4'))
q.rounded_rectangle([1006, 150, 1096, 372], 22, fill=rgb('#f4f4ee')); q.rectangle([1006, 220, 1096, 290], fill=rgb('#0062c5')); q.rounded_rectangle([1030, 116, 1072, 156], 8, fill=rgb('#d62031')); letter(q, 430, 440, 'DU SCHAFFST DAS', 92, '#ffd76a'); letter(q, 1640, 440, 'NUR NOCH 5 KM', 92, '#ffd76a'); M.append(im)
im, q = canvas('#f4efe2'); [q.polygon([(0, 60 + k * 62), (W, 0 + k * 62), (W, 62 + k * 62), (0, 122 + k * 62)], fill=rgb(c)) for k, c in enumerate(('#d62031', '#ef7d22', '#f6c52e', '#3f9a56', '#2f6fb8', '#6b3f8c'))]
for k in range(5):  # doves with a helmet
    x, y = 260 + k * 380, 250 + (-1) ** k * 60; q.ellipse([x - 80, y - 34, x + 70, y + 40], fill=rgb('#ffffff')); q.ellipse([x + 40, y - 74, x + 108, y - 8], fill=rgb('#ffffff')); q.polygon([(x + 104, y - 44), (x + 134, y - 34), (x + 104, y - 26)], fill=rgb('#ef7d22')); q.polygon([(x - 30, y - 20), (x - 130, y - 130), (x + 30, y - 24)], fill=rgb('#eef2f4')); q.polygon([(x - 78, y), (x - 150, y + 34), (x - 70, y + 26)], fill=rgb('#ffffff')); q.pieslice([x + 34, y - 88, x + 112, y - 16], 175, 355, fill=rgb('#17181b')); q.ellipse([x + 76, y - 52, x + 86, y - 42], fill=rgb('#17181b'))
M.append(im)
im, q = canvas('#c7d92e')  # A lion, and people in a hurry.
q.rectangle([0, 420, W, 512], fill=rgb('#3a3d42')); cyclist(q, 1250, 330, 215, '#f4f4ee'); cyclist(q, 1620, 330, 215, '#d62031', '#8a5a3c'); cyclist(q, 1960, 330, 215, '#1f5fc4')
q.ellipse([270, 220, 640, 380], fill=rgb('#d9983a')); [q.line([(330 + k * 90, 340), (290 + k * 110, 440)], fill=rgb('#d9983a'), width=46) for k in range(4)]; q.line([(290, 280), (150, 200), (110, 250)], fill=rgb('#d9983a'), width=20); q.ellipse([80, 230, 140, 290], fill=rgb('#7a3f16'))
for k in range(22): t = math.tau * k / 22; q.polygon([(700, 220), (700 + 170 * math.cos(t), 220 + 170 * math.sin(t)), (700 + 170 * math.cos(t + .34), 220 + 170 * math.sin(t + .34))], fill=rgb('#7a3f16' if k % 2 else '#99531f'))
q.ellipse([600, 120, 800, 320], fill=rgb('#e2a64a')); q.ellipse([690, 210, 830, 300], fill=rgb('#f1cf96')); q.ellipse([780, 206, 824, 236], fill=rgb('#1a1512')); q.ellipse([700, 172, 722, 198], fill=rgb('#1a1512')); q.pieslice([700, 236, 820, 330], 0, 180, fill=rgb('#a02a2a')); letter(q, 480, 70, 'ALLEZ!', 92, '#17181b'); M.append(im)
im, q = canvas('#7c4fa0'); [heart(q, 130 + k * 200, 250 + 60 * math.sin(k * 1.3), 110 + 26 * math.cos(k * 2.1), ('#ff6aa0', '#ffd23f', '#ffffff', '#ff8a4a', '#6ad0e8')[k % 5]) for k in range(10)]; letter(q, W / 2, 250, 'EIN HERZ FÜRS HINTERRAD', 124, '#17181b'); M.append(im)
im, q = canvas('#0f1115')  # Wheels in neon.
for k in range(9):
    x = 120 + k * 226; c = ('#36e0c8', '#ff4fa0', '#ffd23f')[k % 3]; [q.ellipse([x - r, 256 - r, x + r, 256 + r], outline=rgb(c), width=6) for r in (100, 84, 12)]; [q.line([x + 12 * math.cos(t), 256 + 12 * math.sin(t), x + 84 * math.cos(t + .2), 256 + 84 * math.sin(t + .2)], fill=rgb(c), width=3) for t in np.linspace(0, math.tau, 17)]
letter(q, W / 2, 440, 'NACHTS SIND ALLE RÄDER BUNT', 88, '#ffffff'); letter(q, W / 2, 72, 'RUND UM DIE UHR  ·  RUND UM BERLIN', 74, '#36e0c8'); M.append(im)
im, q = canvas('#2f8fc4'); q.rectangle([0, 300, W, 512], fill=rgb('#1d5f8c')); [q.arc([k * 130 - 40, 320 + (k % 3) * 50, k * 130 + 90, 380 + (k % 3) * 50], 180, 360, fill=rgb('#8fd0ee'), width=8) for k in range(17)]
for k, (x, y, r, c) in enumerate(((520, 330, 96, '#f4f4ee'), (860, 366, 58, '#f2c12e'), (1080, 372, 54, '#f2c12e'), (1290, 366, 58, '#f2c12e'), (1530, 374, 52, '#f2c12e'))):  # Ducks, and safety first.
    q.ellipse([x - r * 1.25, y - r * .55, x + r * 1.05, y + r * .75], fill=rgb(c)); q.polygon([(x - r * 1.1, y), (x - r * 1.75, y - r * .75), (x - r * .5, y - r * .35)], fill=rgb(c)); q.pieslice([x - r * .8, y - r * .45, x + r * .5, y + r * .55], 0, 180, fill=dark(rgb(c), .86))
    q.ellipse([x + r * .45, y - r * 1.45, x + r * 1.55, y - r * .35], fill=rgb(c)); q.polygon([(x + r * 1.45, y - r * 1.05), (x + r * 2.05, y - r * .82), (x + r * 1.45, y - r * .62)], fill=rgb('#ef7d22')); q.ellipse([x + r * 1.08, y - r * 1.06, x + r * 1.24, y - r * .90], fill=rgb('#17181b'))
    h = ('#d62031', '#0062c5', '#e8478b', '#3f8a4e', '#7c4fa0')[k]; q.pieslice([x + r * .36, y - r * 1.62, x + r * 1.60, y - r * .52], 180, 360, fill=rgb(h)); q.line([x + r * .62, y - r * 1.08, x + r * .92, y - r * .42], fill=rgb('#22252a'), width=max(4, int(r * .07)))
    for t in (.7, .98, 1.26): q.line([x + r * t, y - r * 1.52, x + r * (t - .06), y - r * 1.16], fill=dark(rgb(h), .6), width=max(4, int(r * .08)))
letter(q, W / 2, 92, 'ENTEN HABEN VORFAHRT', 118, '#ffffff', '#12405f'); M.append(im)
im, q = canvas('#ef7d22'); rays(q, 1024, 256, '#ef7d22', '#f39a3c', 24)
q.ellipse([770, 96, 1278, 440], fill=rgb('#c9803a')); q.ellipse([770, 200, 1278, 336], fill=rgb('#f3dca8')); q.pieslice([770, 96, 1278, 440], 180, 360, fill=rgb('#b86c2c')); [q.ellipse([a, b, a + 14, b + 10], fill=rgb('#ffffff')) for a, b in zip(rng.integers(830, 1210, 150), 118 + np.abs(rng.normal(0, 40, 150)).astype(int))]; q.ellipse([980, 246, 1066, 300], fill=rgb('#b3202c'))
letter(q, 400, 256, 'PFANNKUCHEN', 108, '#ffffff', '#7a3410'); letter(q, 1660, 256, 'KEIN BOLLEN', 108, '#ffffff', '#7a3410'); M.append(im)
im, q = canvas('#ffffff'); cols = ('#d62031', '#f6c52e', '#1f5fc4', '#17181b', '#3f9a56', '#ef7d22')
for k in range(16): x = k * 128; q.rectangle([x, 0, x + 127, 511], fill=rgb(cols[(k * 5) % 6])); t = rgb(cols[(k * 5 + 2) % 6]); (q.pieslice([x - 128, 0, x + 127, 255], 270, 360, fill=t), q.ellipse([x + 14, 270, x + 114, 370], fill=t), q.polygon([(x, 511), (x + 127, 511), (x + 127, 392)], fill=t)) if k % 2 else (q.polygon([(x, 0), (x + 127, 0), (x, 200)], fill=t), q.pieslice([x, 256, x + 255, 511], 90, 270, fill=t))
cyclist(q, 1024, 350, 260, '#ffffff', '#ffffff', '#ffffff'); M.append(im)
assert len(M) == 12
sheet = Image.new('RGB', (2048, 6 * 256))
for i, im in enumerate(M):
    a = np.asarray(im.resize((1024, 256), Image.LANCZOS)).astype(float); a += rng.normal(0, 5, a.shape[:2])[..., None]
    streak = np.asarray(Image.fromarray(rng.integers(0, 255, (3, 200), np.uint8)).resize((1024, 256), Image.BICUBIC)).astype(float) / 255 - .5
    sheet.paste(Image.fromarray(np.clip(a + streak[..., None] * 26, 0, 255).astype(np.uint8)), ((i % 2) * 1024, (i // 2) * 256))
sheet.save(OUT / 'murals.jpg', quality=88)


# --- posters ------------------------------------------------------------------------------------------------

def poster(back, lines, extra=None):
    im = Image.new('RGB', (512, 768), rgb(back)); q = ImageDraw.Draw(im)
    if extra: extra(q)
    for text, y, size, c in lines:
        while font(size).getlength(text) > 470: size -= 2
        q.text((256, y), text, font=font(size), fill=rgb(c), anchor='mm')
    return im


def lola(q): rays(q, 256, 480, '#f2c12e', '#ef8a24', 24); cyclist(q, 250, 520, 210, '#3f8a5a', '#f0c4a0', helmet='#d62031')
def derny(q): q.rectangle([0, 0, 512, 768], fill=rgb('#203a5c')); q.ellipse([150, 120, 480, 450], fill=rgb('#f3dca0')); cyclist(q, 230, 520, 190, '#d9d3c0')
def round_(q): q.ellipse([40, 200, 472, 632], outline=rgb('#ffd064'), width=26); q.ellipse([110, 270, 402, 562], outline=rgb('#ffffff'), width=10); cyclist(q, 250, 470, 130, '#d62031')
def ship(q): q.polygon([(60, 520), (460, 520), (400, 600), (120, 600)], fill=rgb('#f4f4ee')); q.rectangle([150, 450, 370, 520], fill=rgb('#ffffff')); [q.arc([k * 90 - 30, 600, k * 90 + 60, 650], 180, 360, fill=rgb('#8fd0ee'), width=8) for k in range(6)]
P = [poster('#f2c12e', [('LOLA', 110, 190, '#17181b'), ('RADELT', 240, 130, '#17181b'), ('20 MINUTEN. EINE KETTE.', 712, 40, '#17181b')], lola),
     poster('#203a5c', [('GOOD BYE,', 90, 90, '#ffffff'), ('DERNY!', 680, 130, '#f2c12e')], derny),
     poster('#0a1b49', [('6 TAGE BERLIN', 90, 84, '#ffffff'), ('IM VELODROM', 694, 80, '#ffd064')], round_),
     poster('#1d5f8c', [('DAS BOOT', 120, 120, '#ffffff'), ('DES GO', 240, 120, '#f2c12e'), ('IN VOLLER LÄNGE: 118 METER', 712, 36, '#ffffff')], ship),
     poster('#c8302c', [('CURRY', 150, 150, '#ffe27a'), ('MIT', 290, 90, '#ffffff'), ('GEGENWIND', 420, 110, '#ffffff'), ('SCHARF · SCHÄRFER · KREUZBERG', 690, 34, '#ffe27a')]),
     poster('#17181b', [('HEUTE', 140, 130, '#ff4fa0'), ('TECHNO', 300, 140, '#36e0c8'), ('MORGEN AUCH', 460, 90, '#ffffff'), ('EINLASS: VIELLEICHT', 700, 44, '#ff4fa0')]),
     poster('#f4efe2', [('WO IST LEO?', 100, 92, '#c8302c'), ('LÖWE, 190 KG, SCHNELL', 660, 44, '#17181b'), ('BITTE NICHT STREICHELN', 712, 38, '#17181b')], lambda q: ([q.polygon([(256, 370), (256 + 230 * math.cos(t), 370 + 230 * math.sin(t)), (256 + 230 * math.cos(t + .3), 370 + 230 * math.sin(t + .3))], fill=rgb('#7a3f16' if k % 2 else '#99531f')) for k, t in enumerate(np.linspace(0, math.tau, 22)[:-1])], q.ellipse([116, 230, 396, 520], fill=rgb('#e2a64a')), q.ellipse([176, 390, 336, 510], fill=rgb('#f1cf96')), q.ellipse([222, 376, 290, 420], fill=rgb('#1a1512')), [q.ellipse([a, 320, a + 34, 358], fill=rgb('#1a1512')) for a in (176, 302)], q.arc([200, 400, 312, 480], 10, 170, fill=rgb('#1a1512'), width=8))),
     poster('#3f9a56', [('RADWEG', 130, 130, '#ffffff'), ('ENDET', 270, 130, '#ffffff'), ('NIE.', 420, 170, '#ffe27a'), ('IHR VILLERS PRATTE', 700, 44, '#ffffff')])]
sheet = Image.new('RGB', (2048, 1536))
for i, im in enumerate(P): sheet.paste(im, ((i % 4) * 512, (i // 4) * 768))
sheet.resize((1024, 768), Image.LANCZOS).save(OUT / 'posters.jpg', quality=88)
print('ok')
