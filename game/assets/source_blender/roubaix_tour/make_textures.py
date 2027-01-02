"""Textures for the ride through Roubaix (venues/roubaix/tour). Everything is drawn here;
no photographs are used. Run: python make_textures.py  (needs numpy, opencv, pillow)."""
import math, os, random
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../../roubaix_tour")
FONTS = os.path.join(HERE, "../../fonts")
SAIRA = os.path.join(FONTS, "Saira-BlackItalic.ttf")
INTER = os.path.join(FONTS, "Inter-ExtraBoldItalic.otf")
ARCHIVO = os.path.join(HERE, "../stayer/ArchivoBlack-Regular.ttf")
LIME, INK, WHITE = (206, 220, 40), (24, 25, 27), (247, 246, 240)
NAVY, RED = (24, 41, 104), (214, 30, 45)
rng = np.random.default_rng(1896)
random.seed(1896)
os.makedirs(OUT, exist_ok=True)


def noise(size, cells, seed):
    """Tileable value noise 0..1."""
    r = np.random.default_rng(seed)
    grid = r.random((cells, cells)).astype(np.float32)
    grid = np.pad(grid, 2, mode="wrap")
    big = cv2.resize(grid, None, fx=size / cells, fy=size / cells, interpolation=cv2.INTER_CUBIC)
    off = int(2 * size / cells)
    return np.clip(big[off:off + size, off:off + size], 0, 1)


def fbm(size, cells, seed, octaves=4):
    total, amp, out = 0.0, 1.0, np.zeros((size, size), np.float32)
    for o in range(octaves):
        out += amp * noise(size, cells << o, seed + o)
        total += amp
        amp *= 0.5
    return out / total


def save(name, rgb):
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name))


# ---------------------------------------------------------------- cobbles: 2.56 m x 2.56 m
def cobbles(size=1024, rows=16, per_row=12):
    height = np.zeros((size, size), np.float32)
    tone = np.zeros((size, size), np.float32)
    warm = np.zeros((size, size), np.float32)
    rh = size / rows
    for row in range(rows):
        cuts, x = [], (row % 2) * 0.5 * size / per_row + rng.uniform(-9, 9)
        widths = rng.uniform(0.80, 1.2, per_row)
        widths *= size / widths.sum()
        for w in widths:
            cuts.append((x, w))
            x += w
        for x0, w in cuts:
            stone = np.zeros((size, size), np.uint8)
            gap = rng.uniform(3.0, 6.0)
            y0, y1 = row * rh + gap, (row + 1) * rh - gap
            pts = []
            for px, py in [(x0 + gap, y0), (x0 + w - gap, y0), (x0 + w - gap, y1), (x0 + gap, y1)]:
                pts.append([px + rng.uniform(-3.5, 3.5), py + rng.uniform(-3, 3)])
            for shift in (-size, 0, size):
                poly = np.array([[p[0] + shift, p[1]] for p in pts])
                if poly[:, 0].max() < 0 or poly[:, 0].min() > size:
                    continue
                cv2.fillPoly(stone, [np.round(poly * 8).astype(np.int32)], 255, cv2.LINE_AA, 3)
            ys0, ys1 = max(0, int(y0) - 12), min(size, int(y1) + 12)
            part = stone[ys0:ys1]
            # Round the corners, then turn the distance to the joint into a worn dome.
            part = cv2.GaussianBlur(part, (0, 0), 4.2)
            mask = (part > 128).astype(np.uint8)
            dome = np.minimum(cv2.distanceTransform(mask, cv2.DIST_L2, 5) / 17.0, 1.0)
            dome = 1 - (1 - dome) ** 2.2
            level = rng.uniform(0.80, 1.0)
            height[ys0:ys1] = np.maximum(height[ys0:ys1], dome * level)
            tone[ys0:ys1][mask > 0] = rng.uniform(-1, 1)
            warm[ys0:ys1][mask > 0] = rng.uniform(0, 1)
    grain = fbm(size, 64, 3, 4)
    blotch = fbm(size, 6, 9, 4)
    height = height * (0.93 + 0.07 * grain)
    stone = np.stack([146 + 13 * tone + 9 * warm, 141 + 13 * tone + 2 * warm, 134 + 13 * tone - 6 * warm], -1)
    stone *= (0.80 + 0.26 * grain + 0.14 * blotch)[..., None]
    moss = np.clip((fbm(size, 5, 21, 4) - 0.42) * 4, 0, 1)
    joint = np.stack([62 + 6 * moss, 60 + 22 * moss, 49 - 4 * moss], -1) * (0.72 + 0.5 * grain)[..., None]
    a = np.clip(height * 2.6, 0, 1)[..., None]
    albedo = joint * (1 - a) + stone * a
    albedo *= (0.72 + 0.28 * np.clip(height * 1.4, 0, 1))[..., None]
    save("cobbles_albedo.png", albedo)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 5.2
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 5.2
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    save("cobbles_normal.png", n * 127.5 + 127.5)


def asphalt(size=512):
    g = rng.random((size, size)).astype(np.float32)
    g = cv2.GaussianBlur(np.tile(g, (3, 3)), (0, 0), 0.8)[size:2 * size, size:2 * size]
    g = (g - g.mean()) / g.std()
    v = 98 + 7 * g + 26 * (fbm(size, 4, 40, 4) - 0.5)
    save("asphalt.png", np.stack([v, v * 0.995, v * 0.975], -1))


# ---------------------------------------------------------------- facades: 4 x 5 cells of 512 px
CELL = 512


def bricks(w, h, base, spread=13, joint=1.17, seed=0):
    r = np.random.default_rng(seed)
    img = np.zeros((h, w, 3), np.float32)
    img[:] = np.array(base) * joint
    bh, bw = 6, 15
    for i, y in enumerate(range(0, h, bh)):
        for x in range(-(i % 2) * bw // 2, w, bw):
            c = np.array(base) + r.normal(0, spread) * np.array([1, .8, .7])
            img[y:y + bh - 1, max(0, x):max(0, x + bw - 1)] = c
    yy = np.linspace(1.05, 0.90, h)[:, None, None]
    n = cv2.resize(fbm(512, 5, seed + 70, 3), (w, h))
    return img * yy * (0.86 + 0.28 * n)[..., None]


def window(d, x, y, w, h, frame, glass, bars=1, arch=False, sill=(205, 198, 182), blind=0.0, box=None):
    if arch:
        d.pieslice([x - 5, y - w * .22 - 5, x + w + 5, y + w * .5], 180, 360, fill=(190, 178, 158))
        d.pieslice([x, y - w * .22, x + w, y + w * .4], 180, 360, fill=frame)
    else:
        d.rectangle([x - 6, y - 12, x + w + 6, y - 1], fill=(198, 188, 168))
    d.rectangle([x, y, x + w, y + h], fill=frame)
    t = 5
    inner = [x + t, y + t, x + w - t, y + h - t]
    d.rectangle(inner, fill=glass)
    # soft sky reflection and curtains
    d.polygon([(inner[0], inner[1]), (inner[2], inner[1]), (inner[0], inner[3] - h * .25)], fill=tuple(int(c * 1.28) for c in glass))
    d.polygon([(inner[0], inner[1]), (inner[0] + w * .24, inner[1]), (inner[0] + w * .10, inner[3]), (inner[0], inner[3])], fill=(214, 212, 204))
    d.polygon([(inner[2], inner[1]), (inner[2] - w * .24, inner[1]), (inner[2] - w * .10, inner[3]), (inner[2], inner[3])], fill=(206, 204, 197))
    for b in range(1, bars + 1):
        cx = x + w * b / (bars + 1)
        d.rectangle([cx - 2, y, cx + 2, y + h], fill=frame)
    d.rectangle([x, y + h * .30, x + w, y + h * .30 + 4], fill=frame)
    if blind > 0:
        d.rectangle([x + t, y + t, x + w - t, y + t + h * blind], fill=(226, 224, 216))
        for k in range(int(y + t), int(y + t + h * blind), 6):
            d.line([x + t, k, x + w - t, k], fill=(196, 194, 187))
    d.rectangle([x - 7, y + h, x + w + 7, y + h + 8], fill=sill)
    if box:
        d.rectangle([x, y + h - 12, x + w, y + h], fill=(108, 72, 48))
        for _ in range(26):
            fx, fy = x + random.random() * w, y + h - 12 - random.random() * 9
            d.ellipse([fx - 4, fy - 4, fx + 4, fy + 4], fill=random.choice([box, (74, 112, 52), (92, 130, 62)]))


def door(d, x, w, top, colour):
    d.rectangle([x - 6, top - 10, x + w + 6, 512], fill=(198, 188, 168))
    d.rectangle([x, top, x + w, 512], fill=colour)
    dark = tuple(int(c * .72) for c in colour)
    d.rectangle([x + 6, top + 5, x + w - 6, top + 32], fill=(104, 118, 126))
    d.rectangle([x + 8, top + 42, x + w - 8, top + 112], outline=dark, width=3)
    d.rectangle([x + 8, top + 122, x + w - 8, 500], outline=dark, width=3)
    d.ellipse([x + w - 16, top + 112, x + w - 9, top + 119], fill=(214, 190, 96))
    d.rectangle([x - 10, 502, x + w + 10, 512], fill=(150, 146, 138))


def facade(kind, seed):
    random.seed(seed)
    palettes = [(150, 82, 66), (132, 70, 58), (166, 96, 74), (176, 138, 104), (140, 78, 70), (120, 66, 56)]
    base = palettes[kind % len(palettes)]
    if kind in (3, 9):
        base = (208, 200, 184)
    img = Image.fromarray(np.clip(bricks(CELL, CELL, base, 5 if kind in (3, 9) else 12, 1.0 if kind in (3, 9) else 1.14, seed), 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    glass = random.choice([(82, 98, 108), (74, 90, 102), (92, 104, 110)])
    frame = random.choice([WHITE, WHITE, (232, 228, 214), (70, 84, 78)])
    stone = (205, 194, 172)
    # string courses, cornice and plinth
    for y in (0, 246):
        d.rectangle([0, y, CELL, y + (18 if y == 0 else 11)], fill=stone)
        d.rectangle([0, y + (18 if y == 0 else 11), CELL, y + (22 if y == 0 else 14)], fill=(118, 96, 82))
    if kind % 3 == 1:
        for k in range(0, CELL, 24):
            d.rectangle([k, 24, k + 12, 34], fill=stone)
    d.rectangle([0, 470, CELL, CELL], fill=(134, 128, 120) if kind % 2 else (112, 98, 90))
    d.rectangle([CELL - 11, 22, CELL - 5, CELL], fill=(150, 152, 150))  # downpipe
    doors = [(52, 78, 96), (110, 38, 34), (44, 76, 56), (216, 212, 202), (70, 58, 50), (30, 52, 92)]
    arch = kind % 4 == 2
    flowers = random.choice([None, (206, 58, 62), (228, 178, 60), (214, 120, 160)])
    if kind <= 6 or kind == 9:
        up = [(70, 88), (212, 88), (354, 88)] if kind % 2 else [(92, 104), (316, 104)]
        for i, (x, w) in enumerate(up):
            window(d, x, 74, w, 136, frame, glass, 1, arch, blind=random.choice([0, 0, .2, .45]), box=flowers if random.random() < .6 else None)
        if kind % 2:
            door(d, 380, 84, 322, random.choice(doors))
            window(d, 62, 318, 118, 126, frame, glass, 1, arch, blind=random.choice([0, 0, .3]))
            window(d, 216, 318, 118, 126, frame, glass, 1, arch)
        else:
            door(d, 60, 88, 322, random.choice(doors))
            window(d, 216, 306, 214, 140, frame, glass, 2, False, blind=random.choice([0, 0, .25]))
        if kind == 6:  # garage
            d.rectangle([206, 296, 446, 512], fill=(198, 188, 168))
            d.rectangle([214, 306, 438, 512], fill=(222, 220, 212))
            for y in range(316, 512, 22):
                d.line([214, y, 438, y], fill=(186, 184, 176), width=3)
    else:
        signs = {7: ("BOULANGERIE", (116, 44, 34), (250, 226, 160)), 8: ("ESTAMINET DU PAVÉ", (28, 58, 44), (238, 210, 130)),
                 10: ("CYCLES", NAVY, WHITE), 11: ("FRITERIE", RED, (252, 226, 90)),
                 16: ("BOUCHERIE", (150, 26, 34), WHITE), 17: ("TABAC - PRESSE", (36, 40, 46), (240, 92, 60)), 18: ("COIFFEUR", (70, 116, 128), WHITE), 19: ("PHARMACIE", (34, 122, 74), WHITE)}
        text, back, ink = signs[kind]
        for x in (62, 212, 362):
            window(d, x, 72, 90, 132, frame, glass, 1, arch, blind=random.choice([0, .2, 0]))
        d.rectangle([14, 262, CELL - 18, 512], fill=tuple(int(c * .82) for c in back))
        d.rectangle([14, 262, CELL - 18, 314], fill=back)
        font = ImageFont.truetype(ARCHIVO, 40)
        while d.textlength(text, font=font) > 440:
            font = ImageFont.truetype(ARCHIVO, font.size - 2)
        d.text((CELL / 2 - 2, 288), text, font=font, fill=ink, anchor="mm")
        for x0, x1 in ((30, 184), (330, 482)):
            d.rectangle([x0, 330, x1, 484], fill=(232, 220, 190))
            d.rectangle([x0 + 5, 335, x1 - 5, 480], fill=(120, 116, 104))
            for _ in range(26):
                px, py = random.uniform(x0 + 14, x1 - 14), random.uniform(410, 470)
                c = {7: (206, 150, 82), 8: (188, 146, 66), 10: (150, 160, 170), 11: (240, 206, 92), 16: (196, 88, 76), 17: (226, 222, 210), 18: (186, 120, 70), 19: (206, 226, 214)}[kind]
                d.ellipse([px - 9, py - 6, px + 9, py + 6], fill=c)
            d.polygon([(x0 + 5, 335), (x0 + 80, 335), (x0 + 5, 430)], fill=(166, 168, 162))
        door(d, 212, 90, 330, back)
        # striped awning
        for k in range(14, CELL - 18, 40):
            d.polygon([(k, 314), (k + 20, 314), (k + 20, 336), (k + 10, 341), (k, 336)], fill=back)
            d.polygon([(k + 20, 314), (k + 40, 314), (k + 40, 336), (k + 30, 341), (k + 20, 336)], fill=(240, 236, 224))
    return img


def facades():
    atlas = Image.new("RGB", (4 * CELL, 5 * CELL))
    for k in [*range(12), *range(16, 20)]:  # Row 4 is for walls and roofs, row 5 for the shops that came later.
        atlas.paste(facade(k, 100 + k * 7), ((k % 4) * CELL, (k // 4) * CELL))
    # row 4: plain gable brick, clay tiles, slate, garden wall / mill brick
    atlas.paste(Image.fromarray(np.clip(bricks(CELL, CELL, (138, 78, 64), 12, 1.14, 5), 0, 255).astype(np.uint8)), (0, 3 * CELL))
    for i, (base, step) in enumerate([((150, 78, 58), 18), ((84, 88, 96), 14)]):
        tile = np.zeros((CELL, CELL, 3), np.float32)
        r = np.random.default_rng(60 + i)
        for row, y in enumerate(range(0, CELL, step)):
            for x in range(-(row % 2) * step // 2, CELL, step):
                c = np.array(base) + r.normal(0, 9)
                tile[y:y + step, max(0, x):max(0, x + step)] = c
                tile[y + step - 3:y + step, max(0, x):max(0, x + step)] = c * .66
                tile[y:y + step, max(0, x):max(0, x) + 2] = c * .78
        tile *= (0.80 + 0.36 * fbm(512, 5, 90 + i, 3))[..., None]
        atlas.paste(Image.fromarray(np.clip(tile, 0, 255).astype(np.uint8)), ((1 + i) * CELL, 3 * CELL))
    mill = Image.fromarray(np.clip(bricks(CELL, CELL, (134, 72, 58), 10, 1.12, 77), 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(mill)  # textile mill: tall arched windows, as Roubaix has many
    for y in (58, 300):
        for x in (38, 160, 282, 404):
            d.pieslice([x - 6, y - 26, x + 76, y + 50], 180, 360, fill=(196, 182, 156))
            d.pieslice([x, y - 20, x + 70, y + 44], 180, 360, fill=(74, 88, 96))
            d.rectangle([x, y + 10, x + 70, y + 160], fill=(74, 88, 96))
            for k in range(1, 4):
                d.line([x + k * 17.5, y - 14, x + k * 17.5, y + 160], fill=(196, 198, 194), width=3)
            for k in range(0, 6):
                d.line([x, y + 10 + k * 28, x + 70, y + 10 + k * 28], fill=(196, 198, 194), width=3)
            d.rectangle([x - 6, y + 160, x + 76, y + 168], fill=(196, 182, 156))
    atlas.paste(mill, (3 * CELL, 3 * CELL))
    atlas.save(os.path.join(OUT, "facades.png"))


# ---------------------------------------------------------------- banners
def fit(d, text, path, size, width):
    font = ImageFont.truetype(path, size)
    while d.textlength(text, font=font) > width:
        font = ImageFont.truetype(path, font.size - 1)
    return font


def pave(d, box, back, ink, seed, cell=22):
    """Cobble pattern of our own, for banner ends and arch legs."""
    r = random.Random(seed)
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=ink)
    y, row = y0, 0
    while y < y1:
        x = x0 - (row % 2) * cell * .7
        while x < x1:
            w = cell * r.uniform(1.0, 1.6)
            q = [max(x0, x + 2), y + 2, min(x1, x + w - 2), min(y1, y + cell - 2)]
            if q[2] - q[0] > 4 and q[3] - q[1] > 4:
                d.rounded_rectangle(q, radius=min(6, (q[2] - q[0]) / 2, (q[3] - q[1]) / 2), fill=back)
            x += w
        y += cell
        row += 1


WINNERS = [("JOSEF FISCHER", "1896"), ("MAURICE GARIN", "1897 · 1898"), ("OCTAVE LAPIZE", "1909 · 1910 · 1911"),
           ("CHARLES CRUPELANDT", "1912 · 1914"), ("GASTON REBRY", "1931 · 1934 · 1935"), ("RIK VAN STEENBERGEN", "1948 · 1952"),
           ("FAUSTO COPPI", "1950"), ("RIK VAN LOOY", "1961 · 1962 · 1965"), ("EDDY MERCKX", "1968 · 1970 · 1973"),
           ("ROGER DE VLAEMINCK", "1972 · 1974 · 1975 · 1977"), ("FRANCESCO MOSER", "1978 · 1979 · 1980"), ("BERNARD HINAULT", "1981"),
           ("SEAN KELLY", "1984 · 1986"), ("MARC MADIOT", "1985 · 1991"), ("GILBERT DUCLOS-LASSALLE", "1992 · 1993"),
           ("FRANCO BALLERINI", "1995 · 1998"), ("JOHAN MUSEEUW", "1996 · 2000 · 2002"), ("PETER VAN PETEGEM", "2003"),
           ("TOM BOONEN", "2005 · 2008 · 2009 · 2012"), ("FABIAN CANCELLARA", "2006 · 2010 · 2013"), ("GREG VAN AVERMAET", "2017"),
           ("PHILIPPE GILBERT", "2019"), ("LIZZIE DEIGNAN", "2021"), ("ELISA LONGO BORGHINI", "2022"), ("ALISON JACKSON", "2023"),
           ("LOTTE KOPECKY", "2024"), ("PAULINE FERRAND-PRÉVOT", "2025"), ("FRANZISKA KOCH", "2026"),
           ("MATHIEU VAN DER POEL", "2023 · 2024 · 2025"), ("WOUT VAN AERT", "2026")]


def winners():
    """2 x 16 banners of 1024 x 128; the last two cells are blank backgrounds for the player's own banner."""
    atlas = Image.new("RGB", (2048, 2048), INK)
    d = ImageDraw.Draw(atlas)
    for i in range(32):
        x, y = (i % 2) * 1024, (i // 2) * 128
        light = i % 3 != 1
        back, ink = (LIME, INK) if light else (INK, LIME)
        d.rectangle([x, y, x + 1023, y + 127], fill=back)
        pave(d, [x, y, x + 92, y + 127], back, ink, i)
        pave(d, [x + 932, y, x + 1023, y + 127], back, ink, i + 50)
        if i < len(WINNERS):
            name, years = WINNERS[i]
            font = fit(d, name, SAIRA, 74, 800)
            d.text((x + 512, y + 46), name, font=font, fill=ink, anchor="mm")
            d.text((x + 512, y + 101), years, font=fit(d, years, INTER, 38, 760), fill=(96, 96, 40) if light else WHITE, anchor="mm")
    atlas.save(os.path.join(OUT, "winners.png"))


def star(d, cx, cy, r, colour):
    pts = []
    for k in range(10):
        a = -math.pi / 2 + k * math.pi / 5
        q = r if k % 2 == 0 else r * .42
        pts.append((cx + q * math.cos(a), cy + q * math.sin(a)))
    d.polygon(pts, fill=colour)


def board(name, width, height):
    """A sponsor of the stadiums (assets/boarding)."""
    return Image.open(os.path.join(HERE, "../../boarding", name + ".png")).convert("RGB").resize((width, height), Image.LANCZOS)


def arches():
    """Rows of 2048 x 256: beam artwork; bottom row: leg patterns."""
    atlas = Image.new("RGB", (2048, 2048), INK)
    d = ImageDraw.Draw(atlas)

    def sector(row, number, name, stars, ended=False):
        y = row * 256
        d.rectangle([0, y, 2047, y + 255], fill=LIME)
        for x in (0, 1748):
            d.text((x + 150, y + 96), number, font=ImageFont.truetype(SAIRA, 150), fill=INK, anchor="mm")
            if ended:
                d.line([x + 50, y + 168, x + 250, y + 22], fill=INK, width=13)
            w = 42
            for k in range(stars):
                star(d, x + 150 + (k - (stars - 1) / 2) * w, y + 214, 21, INK)
        d.rectangle([300, y, 1747, y + 104], fill=INK)
        for k, who in enumerate(["velodrome-boarding", "wielerpraat-boarding", "euromax-boarding", "pelotonpredictor-boarding"]):
            atlas.paste(board(who, 294, 98), (324 + k * 368, y + 3))
        d.text((1024, y + 178), name, font=fit(d, name, SAIRA, 124, 1400), fill=INK, anchor="mm")

    sector(0, "1", "ROUBAIX (ESPACE CHARLES CRUPELANDT)", 1)
    sector(1, "1", "ROUBAIX (ESPACE CHARLES CRUPELANDT)", 1, True)
    sector(2, "4", "CARREFOUR DE L'ARBRE", 5)
    sector(3, "19", "TROUÉE D'ARENBERG", 5)
    y = 4 * 256
    d.rectangle([0, y, 2047, y + 255], fill=RED)
    d.text((1024, y + 128), "1 KM", font=ImageFont.truetype(SAIRA, 230), fill=WHITE, anchor="mm")
    for x in (300, 1748):
        atlas.paste(WHITE, (x - 270, y + 38), board("velodrome-boarding-rood", 540, 180).convert("L").point(lambda v: max(0, min(255, (v - 100) * 2))))
    y = 5 * 256
    d.rectangle([0, y, 2047, y + 255], fill=NAVY)
    d.rectangle([0, y + 226, 2047, y + 255], fill=LIME)
    d.text((1024, y + 114), "VÉLODROME DE ROUBAIX", font=fit(d, "VÉLODROME DE ROUBAIX", SAIRA, 176, 1840), fill=WHITE, anchor="mm")
    y = 6 * 256
    d.rectangle([0, y, 2047, y + 255], fill=(28, 34, 26))
    d.text((1024, y + 128), "L'ENFER DU NORD", font=ImageFont.truetype(SAIRA, 200), fill=LIME, anchor="mm")
    # legs: lime cobbles, red, navy, dark
    for i, (back, ink) in enumerate([(LIME, INK), (RED, (140, 14, 24)), (NAVY, (14, 24, 66)), (INK, LIME)]):
        pave(d, [i * 512, 7 * 256, i * 512 + 511, 2047], back, ink, 80 + i, 34)
    atlas.save(os.path.join(OUT, "arches.png"))


def boards():
    """Boards for crowd barriers and hand-made signs: 2 x 8 cells of 512 x 128."""
    atlas = Image.new("RGB", (1024, 1024), WHITE)
    d = ImageDraw.Draw(atlas)
    items = [("VÉLODROME", (0, 98, 197), WHITE, SAIRA), ("WielerPraat", WHITE, NAVY, INTER), ("PELOTON PREDICTOR", (22, 120, 92), WHITE, SAIRA),
             ("EUROMAX CYCLING", NAVY, (246, 194, 30), INTER), ("SJAMPANJE", (30, 66, 50), (236, 214, 160), SAIRA), ("ROUBAIX", LIME, INK, SAIRA),
             ("TOUR D'AMBIANCE", (232, 96, 44), WHITE, SAIRA), ("L'ENFER DU NORD", INK, LIME, SAIRA)]
    for i, (text, back, ink, font) in enumerate(items):
        x, y = (i % 2) * 512, (i // 2) * 128
        d.rectangle([x, y, x + 511, y + 127], fill=back)
        d.text((x + 256, y + 64), text, font=fit(d, text, font, 82, 460), fill=ink, anchor="mm")
    hand = [("ALLEZ ALLEZ!", (206, 40, 44)), ("KOM OP HÉ!", (24, 60, 150)), ("GO GO GO", (28, 120, 60)), ("STOEMPEN!", INK),
            ("ICI C'EST ROUBAIX", (206, 40, 44)), ("DE HEL VAN 'T NOORDEN", INK), ("VAS-Y MAMAN", (170, 40, 130)), ("NOG 1 STROOK!", (24, 60, 150))]
    for i, (text, ink) in enumerate(hand):
        x, y = (i % 2) * 512, 512 + (i // 2) * 128
        d.rectangle([x, y, x + 511, y + 127], fill=(240, 234, 216) if i % 3 else (252, 250, 244))
        font = fit(d, text, ARCHIVO, 70, 470)
        layer = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
        ImageDraw.Draw(layer).text((256, 64), text, font=font, fill=ink + (255,), anchor="mm")
        layer = layer.rotate(random.uniform(-2.5, 2.5), Image.BICUBIC)
        atlas.paste(layer, (x, y), layer)
    atlas.save(os.path.join(OUT, "boards.png"))


def leaves(size=512):
    """Four leaf clusters (2 x 2): plane tree, spring green, poplar, forest."""
    atlas = Image.new("RGBA", (size * 2, size * 2), (90, 108, 58, 0))
    tints = [[(118, 138, 66), (142, 156, 82), (94, 116, 54)], [(134, 156, 74), (158, 172, 92), (108, 132, 60)],
             [(84, 112, 58), (104, 128, 66), (66, 92, 48)], [(72, 92, 46), (92, 108, 54), (52, 70, 38)]]
    for q in range(4):
        r = random.Random(300 + q)
        big = Image.new("RGBA", (size * 2, size * 2), tuple(tints[q][2]) + (0,))
        d = ImageDraw.Draw(big)
        for _ in range(5):
            a = r.uniform(0, math.tau)
            d.line([size, size, size + math.cos(a) * size * .8, size + math.sin(a) * size * .8], fill=(96, 82, 62, 255), width=9)
        for _ in range(430 if q < 2 else 640):
            a, rad = r.uniform(0, math.tau), size * .90 * math.sqrt(r.random())
            cx, cy = size + math.cos(a) * rad, size + math.sin(a) * rad
            s, t = r.uniform(20, 40), r.uniform(0, math.tau)
            c = r.choice(tints[q])
            k = r.uniform(.82, 1.14)
            pts = [(cx + math.cos(t + w) * s * l, cy + math.sin(t + w) * s * l) for w, l in
                   [(0, 1.2), (.7, .62), (1.3, .86), (2.2, .5), (3.14, .8), (4.1, .5), (5, .86), (5.6, .62)]]
            d.polygon(pts, fill=tuple(int(min(255, v * k)) for v in c) + (255,))
        atlas.paste(big.resize((size, size), Image.LANCZOS), ((q % 2) * size, (q // 2) * size))
    a = np.array(atlas)
    # Spread leaf colour under the transparent pixels, or mipmaps get a dark fringe.
    rgb, alpha = a[..., :3].astype(np.float32), a[..., 3:].astype(np.float32) / 255
    blur, weight = cv2.GaussianBlur(rgb * alpha, (0, 0), 14), cv2.GaussianBlur(alpha, (0, 0), 14)[..., None]
    fill = blur / np.maximum(weight, 1e-3)
    a[..., :3] = np.clip(np.where(alpha > .5, rgb, np.where(weight > .01, fill, rgb)), 0, 255)
    Image.fromarray(a).save(os.path.join(OUT, "leaves.png"))


def fields(size=512):
    """Four crops (2 x 2, each 10 m x 10 m): rapeseed in bloom, young wheat, ploughed clay, meadow."""
    out = np.zeros((size * 2, size * 2, 3), np.float32)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    for q, (base, stripes, amount) in enumerate([((196, 172, 44), 0, 22), ((92, 126, 52), 34, 16), ((112, 84, 62), 20, 15), ((86, 112, 50), 0, 20)]):
        grain = fbm(size, 128 if q == 0 else 48, 200 + q, 2 if q == 0 else 3) - .5
        big = fbm(size, 3, 230 + q, 3) - .5
        v = np.ones((size, size), np.float32) + big * .35 + grain * amount / 40
        if stripes:
            v += .16 * np.sin(x / size * math.tau * stripes)
        cellpx = np.array(base, np.float32)[None, None] * v[..., None]
        if q == 0:  # green showing between the flowers
            cellpx = np.where((grain < -.16)[..., None], np.array([118, 128, 46], np.float32), cellpx)
        out[(q // 2) * size:(q // 2 + 1) * size, (q % 2) * size:(q % 2 + 1) * size] = cellpx
    save("fields.png", out)


def dust(size=128):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / (size - 1) * 2 - 1
    a = np.clip(1 - np.sqrt(x * x + y * y), 0, 1) ** 1.4 * (0.55 + 0.6 * fbm(size, 4, 8, 3))
    img = np.full((size, size, 4), 255, np.uint8)
    img[..., 3] = np.clip(a * 255, 0, 255)
    Image.fromarray(img).save(os.path.join(OUT, "dust.png"))


if __name__ == "__main__":
    cobbles(); asphalt(); facades(); winners(); arches(); boards(); leaves(); fields(); dust()
    for f in sorted(os.listdir(OUT)):
        print(f, os.path.getsize(os.path.join(OUT, f)) // 1024, "KB")
