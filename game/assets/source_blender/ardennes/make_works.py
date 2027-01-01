"""Artwork of the industrial estate of Villers Pratte: signs, boards and factory walls.

    python3 make_works.py <folder>          (needs Pillow, numpy and cairocffi)

works_signs.png   eight strips of 8 : 1, laid out like ard_arches.png (last row: legs)
works_boards.jpg  twelve boards of 3 : 1, two beside each other
works_walls.png   eight walls of 8 x 8 metres
The logo of Wielerprono is drawn here after the header of wielerprono.be, which has been the
same since 2003; the others come from the boards in the stadiums.
"""
import math, os, random, sys
import cairocffi as cairo
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../roubaix_tour"))
from make_textures import SAIRA, INTER, ARCHIVO, fit, pave

GAME = os.path.join(HERE, "../../..")
OUT = sys.argv[1] if len(sys.argv) > 1 else HERE
INK, WHITE = (24, 25, 27), (246, 244, 234)
SLATE, PRONO = (80, 82, 106), (242, 58, 20)
r = random.Random(2003)

# --- the logo that never changes ---------------------------------------------------------------------------
V, H, R = 21, 19, 15  # Stems, bars, corners; capitals are 100 high.


def box(c, x, y, w, h, corners=(0, 0, 0, 0)):
    a, b, d, e = corners  # top left, top right, bottom right, bottom left
    c.new_sub_path()
    c.arc(x + w - b, y + b, b, -math.pi / 2, 0) if b else c.line_to(x + w, y)
    c.arc(x + w - d, y + h - d, d, 0, math.pi / 2) if d else c.line_to(x + w, y + h)
    c.arc(x + e, y + h - e, e, math.pi / 2, math.pi) if e else c.line_to(x, y + h)
    c.arc(x + a, y + a, a, math.pi, math.pi * 1.5) if a else c.line_to(x, y)
    c.close_path(); c.fill()


def letter(c, ch):
    """Draws one capital at the origin and gives its width."""
    if ch == "W":
        for poly in (((0, 0), (23, 0), (48, 100), (25, 100)), ((47, 14), (66, 14), (48, 100), (30, 100)), ((55, 14), (74, 14), (92, 100), (73, 100)), ((98, 0), (121, 0), (96, 100), (73, 100))):
            c.move_to(*poly[0]); [c.line_to(*q) for q in poly[1:]]; c.close_path(); c.fill()
        return 121
    if ch == "I": box(c, 0, 0, V, 100); return V
    if ch == "E":
        box(c, 0, 0, V + 6, 100, (R, 0, 0, R))
        for y, w in ((0, 66), (41, 58), (100 - H, 66)): box(c, 12, y, w - 12, H)
        return 66
    if ch == "L": box(c, 0, 0, V, 100, (0, 0, 0, R)); box(c, 12, 100 - H, 50, H); return 62
    if ch in "RP":
        box(c, 0, 0, V, 100); box(c, 10, 0, 62, H, (0, R + 2, 0, 0)); box(c, 72 - V, 8, V, 50, (0, 6, R, 0)); box(c, 10, 41, 56, H)
        if ch == "R":
            c.move_to(36, 58); c.line_to(60, 58); c.line_to(74, 100); c.line_to(50, 100); c.close_path(); c.fill()
        return 74
    if ch == "O":
        box(c, 0, 0, 76, H, (R, R, 0, 0)); box(c, 0, 100 - H, 76, H, (0, 0, R, R)); box(c, 0, 10, V, 80); box(c, 76 - V, 10, V, 80); return 76
    if ch == "N":
        box(c, 0, 0, V, 100, (R, 0, 0, 0)); box(c, 76 - V, 0, V, 100, (0, 0, R, 0))
        c.move_to(6, 0); c.line_to(34, 0); c.line_to(70, 100); c.line_to(44, 100); c.close_path(); c.fill()
        return 76


def logo(tall, loose=False):
    """The word as an image with alpha; `loose` = after twenty winters."""
    k = tall / 100.0
    word, gap = "WIELERPRONO", 9
    wide = sum({"W": 121, "I": V, "E": 66, "L": 62, "R": 74, "P": 74, "O": 76, "N": 76}[q] + gap for q in word)
    pad = 40 if loose else 0
    total = Image.new("RGBA", (int(wide * k), int((100 + pad) * k)))
    x = 0.0
    for i, ch in enumerate(word):
        s = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(130 * k), int(100 * k) + 2)
        c = cairo.Context(s); c.scale(k, k)
        rgb = (1, 1, 1) if i < 6 else tuple(v / 255 for v in PRONO)
        c.set_source_rgb(rgb[2], rgb[1], rgb[0])
        w = letter(c, ch)
        c.set_operator(cairo.OPERATOR_CLEAR)  # Nine lines straight through it: this was modern once.
        for q in range(9): c.rectangle(-2, 8.6 + q * 10.4, 140, 1.7 + q * .22); c.fill()
        im = Image.frombuffer("RGBA", (s.get_width(), s.get_height()), bytes(s.get_data()), "raw", "RGBA", s.get_stride(), 1).copy()
        y = 0
        if loose:
            if i == 9: im = im.rotate(-17, Image.BICUBIC, expand=True); y = 17 * k
            if i == 3: im = Image.eval(im, lambda v: v).point(lambda v: v); im.putalpha(im.getchannel("A").point(lambda v: int(v * .28)))
        total.alpha_composite(im, (int(x * k), int(y)))
        x += w + gap
    return total


def header(w, h):
    """Slate that fades to white along the bottom, as on the page."""
    t = np.linspace(0, 1, h)[:, None]
    f = np.clip((t - .72) / .26, 0, 1) ** 1.3
    a = np.array(SLATE)[None] * (1 - f) + np.array((252, 252, 252))[None] * f
    return Image.fromarray(np.repeat(a[:, None], w, 1).astype(np.uint8))


def dirt(im, amount, rust=0.0, seed=1):
    """Rain has run down it for a long time."""
    g = np.random.default_rng(seed); w, h = im.size
    big = lambda cells, tall: np.asarray(Image.fromarray((g.random((max(2, h // tall), max(2, w // cells))) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
    streak = np.clip(big(9, 160) * big(60, 90) * 2.4 - .35, 0, 1); spots = np.clip(big(34, 30) * 1.7 - .85, 0, 1)
    a = np.asarray(im, np.float32); k = np.clip(streak * amount + spots * amount * .8, 0, .85)[..., None]
    a = a * (1 - k) + np.array((62, 55, 47), np.float32) * k
    q = np.clip(big(14, 90) * 2.2 - 1.45, 0, 1)[..., None] * rust
    a = a * (1 - q) + np.array((136, 72, 34), np.float32) * q
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def signs():
    atlas = Image.new("RGB", (2048, 2048), INK); d = ImageDraw.Draw(atlas)
    # 0: the time trial along the river.
    d.rectangle([0, 0, 2047, 255], fill=(20, 74, 84))
    for x in (150, 1898):
        d.rectangle([x - 104, 206, x + 104, 214], fill=WHITE)
        d.text((x, 150), "0 %", font=ImageFont.truetype(SAIRA, 92), fill=WHITE, anchor="mm")
    d.rectangle([300, 0, 1747, 78], fill=WHITE)
    d.text((1024, 38), "CONTRE-LA-MONTRE  ·  TOUT PLAT", font=ImageFont.truetype(SAIRA, 56), fill=(20, 74, 84), anchor="mm")
    d.text((1024, 166), "LES BORDS DE L'AMBLÈVE", font=fit(d, "LES BORDS DE L'AMBLÈVE", SAIRA, 168, 1400), fill=WHITE, anchor="mm")
    # 1: clean, for the banners. 2: as it hangs on the front wall.
    im = header(2048, 256); w = logo(150); im.paste(w, (int(1024 - w.width / 2), 36), w); atlas.paste(im, (0, 256))
    im = header(2048, 256); w = logo(158, True); im.paste(w, (int(1024 - w.width / 2), 22), w); atlas.paste(dirt(im, .55, .75, 5), (0, 512))
    # 3: over the road into the estate. 4: over the oven. 5: on the media house.
    d.rectangle([0, 768, 2047, 1023], fill=(54, 60, 66)); d.rectangle([0, 994, 2047, 1023], fill=(242, 194, 46))
    for x in range(-40, 2100, 90): d.polygon([(x, 1023), (x + 45, 1023), (x + 74, 994), (x + 29, 994)], fill=INK)
    d.text((1024, 878), "ZONING INDUSTRIEL  ·  VILLERS PRATTE", font=fit(d, "ZONING INDUSTRIEL  ·  VILLERS PRATTE", SAIRA, 150, 1860), fill=WHITE, anchor="mm")
    d.rectangle([0, 1024, 2047, 1279], fill=(28, 34, 58)); d.rectangle([22, 1046, 2025, 1257], outline=(214, 178, 96), width=7)
    d.text((1024, 1152), "CRISTALLERIES  VAL-SAINT-GILBERT", font=fit(d, "CRISTALLERIES  VAL-SAINT-GILBERT", INTER, 150, 1860), fill=(236, 206, 128), anchor="mm")
    d.rectangle([0, 1280, 2047, 1535], fill=(0, 88, 198))
    d.text((1024, 1408), "ON AIR  ·  OP DE FIETS  ·  ON AIR", font=fit(d, "ON AIR  ·  OP DE FIETS  ·  ON AIR", SAIRA, 160, 1860), fill=WHITE, anchor="mm")
    d.rectangle([0, 1536, 2047, 1791], fill=(240, 236, 222)); d.rectangle([0, 1536, 2047, 1560], fill=PRONO)
    d.text((1024, 1676), "HEURE LOCALE : 2003", font=fit(d, "HEURE LOCALE : 2003", SAIRA, 170, 1860), fill=SLATE, anchor="mm")
    for i, (back, ink) in enumerate([((20, 74, 84), (12, 54, 62)), (WHITE, (206, 202, 190)), (SLATE, (62, 64, 86)), ((54, 60, 66), (40, 45, 50))]):
        pave(d, [i * 512, 1792, i * 512 + 511, 2047], back, ink, 90 + i, 34)
    atlas.save(os.path.join(OUT, "works_signs.png"))


def ball(d, x, y, q, glass=(196, 214, 236), base=(238, 126, 36)):
    """A crystal ball on a wheel."""
    d.ellipse([x - q * .78, y + q * .74, x + q * .78, y + q * 1.22], outline=base, width=max(3, int(q * .08)))
    for k in range(14):
        a = math.tau * k / 14
        d.line([(x, y + q * .98), (x + math.cos(a) * q * .74, y + q * .98 + math.sin(a) * q * .22)], fill=base, width=max(2, int(q * .025)))
    d.ellipse([x - q * .72, y - q * .72, x + q * .72, y + q * .72], fill=glass)
    d.ellipse([x - q * .62, y - q * .62, x + q * .56, y + q * .5], fill=tuple(min(255, c + 24) for c in glass))
    d.arc([x - q * .52, y - q * .52, x + q * .52, y + q * .52], 190, 260, fill=(255, 255, 255), width=max(3, int(q * .09)))
    s = q * .16; cx, cy = x + q * .24, y - q * .1
    d.polygon([(cx, cy - s), (cx + s * .25, cy - s * .25), (cx + s, cy), (cx + s * .25, cy + s * .25), (cx, cy + s), (cx - s * .25, cy + s * .25), (cx - s, cy), (cx - s * .25, cy - s * .25)], fill=(255, 255, 255))


def boards():
    W, H_ = 1024, 341
    atlas = Image.new("RGB", (2048, 2048), INK)
    def put(i, im): atlas.paste(im, ((i % 2) * W, round((i // 2) * 2048 / 6)))
    def art(i, file, back):
        im = Image.open(os.path.join(GAME, file)).convert("RGB"); k = min(W / im.width, H_ / im.height)
        im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS); cell = Image.new("RGB", (W, H_), back)
        if back is None: cell = Image.new("RGB", (W, H_), im.getpixel((3, im.height // 2)))
        cell.paste(im, ((W - im.width) // 2, (H_ - im.height) // 2)); put(i, cell)
    art(0, "assets/bars/pursoet_identity.png", None); art(1, "assets/kiosks/chasse-patate-boarding.png", None)
    art(2, "assets/kiosks/kopwerk-koffie-boarding.png", None); art(3, "assets/boarding/wielerpraat-boarding.png", None); art(4, "assets/boarding/pelotonpredictor-boarding.png", None)
    # 5: what the glassworks are proud of.
    im = Image.new("RGB", (W, H_), (28, 34, 58)); d = ImageDraw.Draw(im)
    d.rectangle([12, 12, W - 13, H_ - 13], outline=(214, 178, 96), width=5); ball(d, 160, 142, 128, base=(214, 178, 96))
    d.text((620, 84), "BOULES DE CRISTAL", font=fit(d, "BOULES DE CRISTAL", INTER, 96, 640), fill=(236, 206, 128), anchor="mm")
    d.text((620, 180), "fournisseur attitré de", font=ImageFont.truetype(INTER, 48), fill=WHITE, anchor="mm")
    d.text((620, 256), "PELOTON PREDICTOR", font=fit(d, "PELOTON PREDICTOR", ARCHIVO, 80, 640), fill=(255, 150, 60), anchor="mm"); put(5, im)
    # 6: the page itself, as a hoarding. Best seen on a screen of long ago.
    im = Image.new("RGB", (W, H_), (106, 106, 107)); d = ImageDraw.Draw(im)
    d.rectangle([60, 10, W - 61, H_ - 11], fill=(255, 255, 255)); im.paste(header(W - 120, 74), (60, 10)); w = logo(46); im.paste(w, (74, 20), w)
    d.rectangle([60, H_ - 46, W - 61, H_ - 11], fill=(62, 64, 88)); d.text((W / 2, H_ - 29), "© 2003-2024 Wielerprono.be", font=ImageFont.truetype(INTER, 20), fill=WHITE, anchor="mm")
    d.line([(W / 2, 90), (W / 2, H_ - 56)], fill=(60, 60, 60), width=2); f, g = ImageFont.truetype(INTER, 23), ImageFont.truetype(ARCHIVO, 30)
    for k, line in enumerate(("Welkom,", "Veel pronoplezier.")): d.text((W / 2 - 18, 118 + k * 40), line, font=f, fill=INK, anchor="rm")
    for k, line in enumerate(("Welcome,", "Have fun with our game.")): d.text((W / 2 + 18, 118 + k * 40), line, font=f, fill=INK, anchor="lm")
    for x, a, text in ((W / 2 - 18, "rm", "NEDERLANDS"), (W / 2 + 18, "lm", "ENGLISH")):
        d.text((x, 216), text, font=g, fill=INK, anchor=a); b = d.textbbox((x, 216), text, font=g, anchor=a); d.line([(b[0], b[3] + 3), (b[2], b[3] + 3)], fill=INK, width=3)
    d.text((W / 2, 272), "beste weergave: 800 × 600", font=ImageFont.truetype(INTER, 19), fill=(120, 120, 124), anchor="mm"); put(6, dirt(im, .22, .4, 8))
    # 7: listed.
    im = Image.new("RGB", (W, H_), (240, 238, 228)); d = ImageDraw.Draw(im); d.rectangle([10, 10, W - 11, H_ - 11], outline=(60, 74, 128), width=8)
    d.polygon([(70, 60), (240, 60), (240, 190), (155, 284), (70, 190)], fill=(60, 74, 128)); d.polygon([(155, 74), (228, 150), (155, 226), (82, 150)], fill=(240, 238, 228))
    d.text((155, 150), "2003", font=ImageFont.truetype(ARCHIVO, 44), fill=(60, 74, 128), anchor="mm")
    d.text((640, 92), "BESCHERMD WEBDESIGN", font=fit(d, "BESCHERMD WEBDESIGN", ARCHIVO, 76, 720), fill=INK, anchor="mm")
    d.text((640, 176), "Aan deze site mag niets", font=ImageFont.truetype(INTER, 52), fill=INK, anchor="mm"); d.text((640, 244), "veranderd worden", font=ImageFont.truetype(INTER, 52), fill=INK, anchor="mm"); put(7, im)
    # 8: the display over the gate; the figures are added in the game.
    im = Image.new("RGB", (W, H_), (18, 20, 22)); d = ImageDraw.Draw(im); d.rectangle([8, 8, W - 9, H_ - 9], outline=(70, 74, 78), width=8)
    d.text((W / 2, 84), "UITSLAGENVERWERKING", font=fit(d, "UITSLAGENVERWERKING", SAIRA, 96, 900), fill=(255, 176, 40), anchor="mm")
    d.rectangle([70, 146, W - 71, 214], outline=(255, 176, 40), width=6)
    d.text((W / 2 - 130, 272), "even geduld a.u.b.", font=ImageFont.truetype(SAIRA, 56), fill=(255, 176, 40), anchor="mm"); put(8, im)
    # 9: who is where.
    im = Image.new("RGB", (W, H_), (18, 58, 124)); d = ImageDraw.Draw(im)
    names = [("KOPWERK", "torréfaction"), ("CHASSE PATATE", "frites"), ("PURSOET", "limonade"), ("VAL-SAINT-GILBERT", "boules de cristal"), ("WIELERPRONO", "résultats : patience"), ("WIELERPRAAT", "radio & tv")]
    for k, (a, b) in enumerate(names):
        y = 30 + k * 51; d.rectangle([24, y - 18, W - 25, y + 26], fill=(244, 243, 236)); d.text((44, y + 4), a, font=ImageFont.truetype(ARCHIVO, 34), fill=(18, 58, 124), anchor="lm"); d.text((W - 90, y + 4), b, font=ImageFont.truetype(INTER, 30), fill=INK, anchor="rm")
        d.polygon([(W - 62, y + 18), (W - 48, y - 12), (W - 34, y + 18)], fill=(206, 30, 44))
    put(9, im)
    # 10: on the door. 11: on the parcels of the post.
    im = Image.new("RGB", (W, H_), (250, 246, 226)); d = ImageDraw.Draw(im)
    d.text((W / 2, 88), "Uitslag van zondag?", font=fit(d, "Uitslag van zondag?", ARCHIVO, 90, 900), fill=(30, 50, 120), anchor="mm"); d.text((W / 2, 182), "Ten vroegste donderdag.", font=fit(d, "Ten vroegste donderdag.", ARCHIVO, 80, 900), fill=(176, 34, 40), anchor="mm")
    d.text((W / 2, 272), "(welke donderdag, dat weten we nog niet)", font=ImageFont.truetype(INTER, 40), fill=INK, anchor="mm"); put(10, im)
    im = Image.new("RGB", (W, H_), (206, 176, 128)); d = ImageDraw.Draw(im); d.rectangle([0, 130, W, 200], fill=(188, 154, 104))
    d.text((W / 2, 100), "UITSLAGEN", font=ImageFont.truetype(ARCHIVO, 130), fill=(120, 40, 30), anchor="mm"); d.text((W / 2, 254), "DRINGEND  ·  2019", font=ImageFont.truetype(ARCHIVO, 70), fill=(120, 40, 30), anchor="mm"); put(11, im)
    atlas.save(os.path.join(OUT, "works_boards.jpg"), quality=88)


def walls():
    S = 512
    def bricks(tone, spread=.12, mortar=.8):
        im = Image.new("RGB", (S, S), tuple(int(c * mortar) for c in tone)); d = ImageDraw.Draw(im)
        for row in range(64):
            off = 8 if row % 2 else 0
            for q in range(-1, 33):
                k = r.uniform(1 - spread, 1 + spread); d.rectangle([q * 16 + off, row * 8, q * 16 + off + 14, row * 8 + 6], fill=tuple(min(255, int(c * k)) for c in tone))
        return im, d
    glass, lit = (46, 56, 64), (244, 206, 128)
    cells = []
    # 0: the headquarters, upper floors. Hardly a pane is whole.
    im, d = bricks((132, 74, 58), .16)
    for x in (28, 276):
        for y in (40, 290):
            w, h = 208, 180
            d.rectangle([x - 8, y - 14, x + w + 8, y + h + 12], fill=(150, 140, 124)); d.rectangle([x, y, x + w, y + h], fill=(74, 78, 74))
            for a in range(6):
                for b in range(5):
                    q = [x + 4 + a * 34, y + 4 + b * 35, x + 34 + a * 34, y + 35 + b * 35]; k = r.random()
                    d.rectangle(q, fill=(92, 106, 106) if k < .42 else (120, 130, 124) if k < .55 else (16, 17, 18))
                    if .55 < k < .75: d.polygon([(q[0], q[1]), (q[0] + r.randrange(8, 24), q[1]), (q[0], q[1] + r.randrange(8, 26))], fill=(104, 118, 116))
            if (x, y) in ((276, 40), (28, 290)):
                for b in range(4): d.polygon([(x - 6, y + 8 + b * 46), (x + w + 8, y + 2 + b * 46 + r.randrange(-6, 10)), (x + w + 8, y + 34 + b * 46), (x - 6, y + 40 + b * 46)], fill=(158 - b * 6, 124 - b * 5, 82))
    cells.append(dirt(im, .5, .3, 11))
    # 1: its ground floor: doors that rusted shut, posters on top of each other.
    im, d = bricks((120, 68, 54), .16)
    d.rectangle([40, 90, 300, 511], fill=(96, 82, 70))
    for y in range(96, 512, 14): d.rectangle([46, y, 294, y + 9], fill=(118 + r.randrange(-10, 10), 84, 62))
    d.rectangle([352, 200, 462, 511], fill=(70, 66, 60)); d.rectangle([362, 212, 452, 511], fill=(58, 74, 66)); d.rectangle([372, 230, 442, 300], fill=(22, 24, 24))
    for k in range(9):
        x, y = 310 + r.randrange(0, 40), 330 + r.randrange(0, 120); d.rectangle([x - 6, y, x + 30, y + 44], fill=r.choice([(214, 206, 180), (190, 70, 50), (90, 110, 150), (220, 190, 90)]))
    cells.append(dirt(im, .5, .6, 12))
    # 2: the glassworks: round arches, and fire behind them.
    im, d = bricks((156, 92, 66), .08)
    for x in (40, 296):
        d.rectangle([x - 12, 150, x + 188, 420], fill=(214, 200, 172)); d.pieslice([x - 12, 50, x + 188, 250], 180, 360, fill=(214, 200, 172))
        d.rectangle([x, 150, x + 176, 410], fill=lit); d.pieslice([x, 62, x + 176, 238], 180, 360, fill=lit)
        for a in range(1, 4): d.line([(x + a * 44, 66), (x + a * 44, 410)], fill=(60, 56, 52), width=6)
        for y in (150, 236, 322): d.line([(x, y), (x + 176, y)], fill=(60, 56, 52), width=6)
    d.rectangle([0, 0, 511, 22], fill=(214, 200, 172)); d.rectangle([0, 470, 511, 511], fill=(126, 118, 104)); cells.append(im)
    # 3: the roastery.
    im, d = bricks((104, 62, 44), .10)
    for x in (46, 206, 366):
        d.rectangle([x - 8, 70, x + 108, 440], fill=(72, 42, 30)); d.rectangle([x, 80, x + 100, 430], fill=lit if x == 206 else glass)
        for a in (1, 2): d.line([(x + a * 33, 80), (x + a * 33, 430)], fill=(30, 26, 24), width=5)
        for y in range(80, 431, 58): d.line([(x, y), (x + 100, y)], fill=(30, 26, 24), width=5)
    d.rectangle([0, 0, 511, 30], fill=(224, 116, 44)); cells.append(im)
    # 4: yellow steel. 5: white tiles with a band of teal. 6: a wall of glass. 7: grey steel.
    def steel(tone):
        im = Image.new("RGB", (S, S)); d = ImageDraw.Draw(im)
        for x in range(0, S, 16):
            for q, k in enumerate((.80, .92, 1.0, 1.0, .96, .90, .84, .78)): d.rectangle([x + q * 2, 0, x + q * 2 + 1, S], fill=tuple(min(255, int(c * k)) for c in tone))
        return im, d
    im, d = steel((246, 196, 24)); d.rectangle([0, 330, 511, 384], fill=(14, 66, 38)); d.rectangle([60, 150, 451, 230], fill=glass)
    for x in range(60, 452, 56): d.line([(x, 150), (x, 230)], fill=(240, 236, 220), width=6)
    d.rectangle([0, 0, 511, 26], fill=(14, 66, 38)); cells.append(im)
    im = Image.new("RGB", (S, S), (222, 220, 208)); d = ImageDraw.Draw(im)
    for a in range(16):
        for b in range(16):
            k = r.uniform(.96, 1.03); d.rectangle([a * 32, b * 32, a * 32 + 30, b * 32 + 30], fill=tuple(min(255, int(c * k)) for c in (242, 240, 230)))
    d.rectangle([0, 96, 511, 150], fill=(6, 72, 74)); d.rectangle([0, 160, 511, 176], fill=(255, 106, 14))
    for x in (90, 256, 422): d.ellipse([x - 58, 238, x + 58, 354], fill=(6, 72, 74)); d.ellipse([x - 46, 250, x + 46, 342], fill=lit if x == 256 else (70, 104, 112))
    cells.append(im)
    im = Image.new("RGB", (S, S), (34, 66, 104)); d = ImageDraw.Draw(im)
    for a in range(8):
        for b in range(6):
            k = r.uniform(.82, 1.2); on = r.random() < .16
            d.rectangle([a * 64 + 3, b * 85 + 3, a * 64 + 61, b * 85 + 82], fill=lit if on else tuple(min(255, int(c * k)) for c in (62, 112, 164)))
            if not on: d.polygon([(a * 64 + 3, b * 85 + 60), (a * 64 + 61, b * 85 + 16), (a * 64 + 61, b * 85 + 34), (a * 64 + 3, b * 85 + 78)], fill=tuple(min(255, int(c * k + 22)) for c in (62, 112, 164)))
    cells.append(im)
    im, d = steel((150, 154, 156)); cells.append(dirt(im, .4, .3, 17))
    atlas = Image.new("RGB", (4 * S, 2 * S))
    for i, c in enumerate(cells): atlas.paste(c, ((i % 4) * S, (i // 4) * S))
    atlas.save(os.path.join(OUT, "works_walls.png"))


if __name__ == "__main__":  # ../berlin/make_art.py borrows the logo.
    signs(); boards(); walls()
