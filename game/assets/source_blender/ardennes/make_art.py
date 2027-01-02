"""Artwork around Villers Pratte: arches, boards and the house fronts of the town.

    python3 make_art.py <folder>          (needs Pillow and numpy)
"""
import math, os, random, sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../roubaix_tour"))
from make_textures import SAIRA, INTER, ARCHIVO, fit, pave  # same hand, same letters

OUT = sys.argv[1]
WINE, INK, WHITE, SPRUCE, GOLD, NAVY = (142, 22, 40), (24, 25, 27), (246, 244, 234), (24, 62, 46), (238, 186, 60), (18, 38, 104)


def boar(d, ox, oy, k, ink):
    """Wild boar on the run, 120 x 80 units, facing right."""
    P = lambda *q: [(ox + x * k, oy + y * k) for x, y in q]
    d.polygon(P((8, 34), (14, 22), (30, 14), (52, 8), (72, 10), (86, 18), (96, 22), (100, 14), (103, 24), (112, 34), (120, 44), (117, 50), (104, 50), (94, 54), (84, 60), (60, 60), (34, 60), (20, 58), (10, 48)), fill=ink)
    for x in range(26, 88, 7): d.polygon(P((x, 13), (x - 6, 3), (x + 6, 12)), fill=ink)
    for a in ((22, 54, 8, 78), (32, 56, 24, 80), (80, 56, 92, 78), (90, 52, 108, 72)):
        d.line(P((a[0], a[1]), (a[2], a[3])), fill=ink, width=int(7 * k))
    d.line(P((10, 34), (2, 30), (3, 22)), fill=ink, width=max(1, int(2.4 * k)))
    d.line(P((108, 48), (112, 41)), fill=WHITE, width=max(1, int(2.6 * k)))
    d.ellipse([*P((99, 30))[0], *P((102, 33))[0]], fill=WHITE)


def arches():
    """Rows of 2048 x 256, like flanders/hill_arches.png; bottom row: leg patterns."""
    atlas = Image.new("RGB", (2048, 2048), INK)
    d = ImageDraw.Draw(atlas)
    climbs = [("LA REDOUTE", "19 %"), ("COL DU ROSIER", "9 %"), ("CÔTE DE STOCKEU", "18 %"), ("ROCHE-AUX-FAUCONS", "12 %")]
    for row, (name, steep) in enumerate(climbs):
        y = row * 256
        d.rectangle([0, y, 2047, y + 255], fill=WINE)
        for x in (150, 1898):
            d.polygon([(x - 104, y + 214), (x + 104, y + 214), (x + 104, y + 96)], fill=WHITE)
            d.text((x - 6, y + 74), steep, font=ImageFont.truetype(SAIRA, 88), fill=WHITE, anchor="mm")
        d.rectangle([300, y, 1747, y + 78], fill=WHITE)
        d.text((1024, y + 38), "LES CÔTES DE LA DOYENNE", font=ImageFont.truetype(SAIRA, 58), fill=WINE, anchor="mm")
        d.text((1024, y + 166), name, font=fit(d, name, SAIRA, 176, 1400), fill=WHITE, anchor="mm")
    y = 4 * 256
    d.rectangle([0, y, 2047, y + 255], fill=NAVY)
    d.text((1024, y + 118), "VILLERS PRATTE", font=ImageFont.truetype(SAIRA, 190), fill=GOLD, anchor="mm")
    d.rectangle([0, y + 226, 2047, y + 255], fill=GOLD)
    y = 5 * 256
    d.rectangle([0, y, 2047, y + 255], fill=SPRUCE)
    boar(d, 50, y + 40, 2.1, WHITE); boar(d, 1750, y + 40, 2.1, WHITE)
    d.text((1024, y + 128), "BIENVENUE EN ARDENNE", font=fit(d, "BIENVENUE EN ARDENNE", SAIRA, 176, 1380), fill=WHITE, anchor="mm")
    y = 6 * 256
    d.rectangle([0, y, 2047, y + 255], fill=(236, 98, 42))
    d.text((1024, y + 128), "BAR À CHAMPAGNE  ·  292 m", font=fit(d, "BAR À CHAMPAGNE  ·  292 m", SAIRA, 170, 1900), fill=WHITE, anchor="mm")
    for i, (back, ink) in enumerate([(WINE, (108, 12, 28)), (WHITE, (206, 202, 190)), (NAVY, (30, 54, 132)), (SPRUCE, (16, 46, 34))]):
        pave(d, [i * 512, 7 * 256, i * 512 + 511, 2047], back, ink, 80 + i, 34)
    atlas.save(os.path.join(OUT, "ard_arches.png"))


def boards():
    atlas = Image.new("RGB", (1024, 1024), WHITE)
    d = ImageDraw.Draw(atlas)
    items = [("VÉLODROME", (0, 98, 197), WHITE, SAIRA), ("WielerPraat", WHITE, NAVY, INTER), ("PELOTON PREDICTOR", (22, 120, 92), WHITE, SAIRA),
             ("EUROMAX CYCLING", NAVY, (250, 190, 30), INTER), ("SJAMPANJE", SPRUCE, (226, 206, 150), SAIRA), ("VILLERS PRATTE", WINE, WHITE, SAIRA),
             ("TOUR D'AMBIANCE", (236, 98, 42), WHITE, SAIRA), ("LA DOYENNE", WHITE, WINE, SAIRA),
             ("ALLEZ ALLEZ!", WHITE, (206, 30, 44), ARCHIVO), ("COURAGE!", (238, 234, 218), (24, 60, 150), ARCHIVO), ("ÇA GLISSE", WHITE, INK, ARCHIVO), ("ENCORE 1 VIRAGE*", GOLD, INK, ARCHIVO),
             ("GAUFRES EN HAUT", (238, 234, 218), (150, 82, 16), ARCHIVO), ("TODI TOT DREÛT", WHITE, (26, 120, 60), ARCHIVO), ("MAMAN REGARDE", (238, 234, 218), (176, 34, 130), ARCHIVO), ("* C'EST FAUX", GOLD, INK, ARCHIVO)]
    for i, (text, back, ink, face) in enumerate(items):
        x, y = (i % 2) * 512, (i // 2) * 128
        d.rectangle([x, y, x + 511, y + 127], fill=back)
        d.text((x + 256, y + 64), text, font=fit(d, text, face, 92, 468), fill=ink, anchor="mm")
    atlas.save(os.path.join(OUT, "ard_boards.png"))


def wares(d, kind):
    """What lies in the window of the butcher, the bookshop, the cheesemonger, the florist, the newsagent, the ironmonger, the chocolatier and the hairdresser."""
    r = random.Random(kind)
    for q in range(6):
        x = 46 + q * 46
        if kind == 0: d.line([x + 14, 510, x + 14, 530], fill=(70, 62, 54), width=3); d.ellipse([x + 2, 528, x + 26, 592], fill=[(168, 62, 50), (196, 110, 92)][q % 2])
        elif kind == 1:
            for k in range(3): d.rectangle([x + k * 13, 548 - r.randrange(14), x + 11 + k * 13, 598], fill=r.choice([(140, 40, 44), (38, 74, 110), (52, 96, 70), (206, 150, 70)]))
        elif kind == 2: d.pieslice([x - 4, 548, x + 40, 604], 180 + 40 * (q % 2), 360, fill=[(232, 180, 60), (246, 222, 150)][q % 2])
        elif kind == 3:
            d.rectangle([x + 4, 576, x + 28, 600], fill=(150, 84, 50))
            for k in range(5): a = k * 1.3; d.ellipse([x + 8 + 13 * math.cos(a), 552 + 13 * math.sin(a), x + 24 + 13 * math.cos(a), 568 + 13 * math.sin(a)], fill=r.choice([(214, 70, 90), (240, 236, 224), (92, 130, 62), (150, 90, 170)]))
        elif kind == 4: d.rectangle([x, 540, x + 34, 594], fill=(238, 234, 222)); d.rectangle([x + 4, 546, x + 30, 554], fill=(40, 44, 60)); d.rectangle([x + 4, 560, x + 30, 578], fill=r.choice([(160, 90, 70), (90, 120, 150), (110, 130, 90)]))
        elif kind == 5: d.line([x + 14, 530, x + 14, 596], fill=(120, 84, 50), width=6); d.rectangle([x, 522, x + 28, 536], fill=(110, 118, 124))
        elif kind == 6:
            for k in range(3): d.rectangle([x + k * 5, 582 - k * 16, x + 34 - k * 5, 597 - k * 16], fill=[(78, 42, 28), (128, 76, 46), (232, 212, 180)][(k + q) % 3])
        elif kind == 7 and q % 2 == 0: d.ellipse([x + 6, 526, x + 40, 568], fill=(228, 190, 160)); d.pieslice([x, 516, x + 46, 566], 180, 360, fill=r.choice([(60, 40, 30), (176, 110, 50), (40, 36, 40)])); d.rectangle([x + 14, 566, x + 32, 600], fill=(240, 236, 224))


def home(d, n, wood, stone, glass, lit, frame, beam):
    """The ground floor of a house without a shop: a front door, two windows with the curtains drawn, a step."""
    dark = tuple(int(c * .62) for c in stone)
    if wood: d.rectangle([0, 450, 511, 639], fill=tuple(int(c * .80) for c in stone))
    for side in range(8): d.rectangle([side * 66 - 20, 606 if side % 2 else 612, side * 66 + 42, 639], fill=tuple(int(c * (.66 + .05 * (side % 3))) for c in stone))
    flip = n % 3 == 1; X = lambda a, b: (512 - b, 512 - a) if flip else (a, b)
    paint = [(70, 44, 34), (38, 72, 88), (118, 34, 38), (44, 76, 56), (210, 204, 190), (58, 62, 84), (132, 88, 44), (36, 40, 44)][n % 8]
    for cx in (92, 246):
        a, b = X(cx - 44, cx + 44); mid = (a + b) / 2
        d.rectangle([a - 8, 474, b + 8, 592], fill=beam if wood else (196, 188, 170)); d.rectangle([a, 482, b, 582], fill=frame)
        on = (n + cx) % 3 == 0
        for k in (0, 1):
            for m in (0, 1): d.rectangle([a + 5 + k * 44, 487 + m * 49, a + 40 + k * 44, 528 + m * 49], fill=lit if on else glass)
        for q in (-1, 1): d.polygon([(mid + q * 39, 487), (mid + q * 12, 487), (mid + q * 30, 577), (mid + q * 39, 577)], fill=(226, 222, 210))
        if n % 2 == 0:  # Shutters in the colour of the door.
            for q in (-1, 1): d.rectangle([mid + q * 62 - 12, 480, mid + q * 62 + 12, 586], fill=paint if sum(paint) < 560 else (120, 126, 120))
        else:
            d.rectangle([a - 6, 578, b + 6, 592], fill=(110, 74, 50))
            for k in range(9): d.ellipse([a - 4 + k * 11, 566 + (k * 7) % 9, a + 9 + k * 11, 579 + (k * 7) % 9], fill=[(198, 62, 70), (84, 122, 58), (226, 182, 74)][(k + n) % 3])
    a, b = X(372, 462)
    d.rectangle([a - 12, 468, b + 12, 639], fill=beam if wood else (196, 188, 170)); d.rectangle([a, 480, b, 639], fill=paint)
    shade = tuple(int(c * .72) for c in paint)
    d.rectangle([a + 10, 488, b - 10, 512], fill=lit if n % 2 else glass); d.rectangle([a + 12, 522, b - 12, 566], outline=shade, width=4); d.rectangle([a + 12, 576, b - 12, 622], outline=shade, width=4)
    k = a + 14 if flip else b - 14; d.ellipse([k - 5, 566, k + 5, 576], fill=(220, 190, 96)); d.rectangle([a - 18, 628, b + 18, 639], fill=dark)


def fronts():
    """Eight fronts, 512 x 640 each: 6.4 m wide, 8 m high; grey stone and timber frames."""
    atlas = Image.new("RGB", (2048, 3840))
    r = random.Random(1980)
    names = ["BOULANGERIE", "FRITERIE", "CAFÉ DES SPORTS", "GAUFRES", "PÉKET", "CYCLES", "HÔTEL DE LA GARE", "PHARMACIE",
             "BOUCHERIE", "LIBRAIRIE", "FROMAGERIE", "FLEURISTE", "TABAC - PRESSE", "QUINCAILLERIE", "CHOCOLATIER", "COIFFEUR"] + [None] * 8  # And then the houses where people just live.
    for n, name in enumerate(names):
        wood = n % 2 == 1
        stone = [(142, 136, 124), (206, 196, 172), (164, 150, 128), (222, 212, 188), (130, 126, 120), (214, 192, 150), (178, 118, 92), (232, 226, 208),
                 (152, 146, 134), (226, 214, 184), (136, 128, 114), (238, 230, 210), (170, 128, 104), (204, 186, 152), (120, 118, 116), (216, 202, 176),
                 (146, 138, 124), (230, 222, 200), (168, 152, 126), (208, 190, 158), (126, 124, 120), (240, 234, 218), (172, 112, 88), (220, 206, 172)][n]
        cell = Image.new("RGB", (512, 640), stone); d = ImageDraw.Draw(cell)
        if not wood:  # rubble stone in courses
            y = 0
            while y < 640:
                h = r.randrange(16, 30); x = -r.randrange(0, 40)
                while x < 512:
                    w = r.randrange(28, 80); k = r.uniform(.84, 1.10)
                    d.rectangle([x + 1, y + 1, x + w - 2, y + h - 2], fill=tuple(min(255, int(c * k)) for c in stone)); x += w
                y += h
        beam = (66, 48, 36)
        if wood:
            for y in (4, 196, 392, 436): d.rectangle([0, y, 511, y + 13], fill=beam)
            for x in (0, 122, 246, 372, 498): d.rectangle([x, 0, x + 13, 440], fill=beam)
            for x, y, w, h, flip in ((14, 210, 108, 182, 0), (386, 210, 112, 182, 1), (14, 18, 108, 178, 1), (386, 18, 112, 178, 0)):
                a, b = ((x, y + h), (x + w, y)) if flip else ((x, y), (x + w, y + h))
                d.line([a, b], fill=beam, width=12)
        glass, lit, frame = (52, 64, 76), (240, 206, 130), (238, 234, 222)
        for y, h in ((54, 112), (244, 122)):
            for i in range(3):
                cx = 256 + (i - 1) * (126 if wood else 150)
                if wood and i != 1: cx += 0
                w = 78
                d.rectangle([cx - w / 2 - 7, y - 8, cx + w / 2 + 7, y + h + 9], fill=(196, 188, 170) if not wood else beam)
                d.rectangle([cx - w / 2, y, cx + w / 2, y + h], fill=frame)
                on = r.random() < .45
                for a in (0, 1):
                    for b in (0, 1, 2):
                        d.rectangle([cx - w / 2 + 4 + a * w / 2, y + 4 + b * h / 3, cx - 4 + a * w / 2, y + h / 3 - 2 + b * h / 3], fill=lit if on else glass)
                if not wood:
                    for q in (-1, 1): d.rectangle([cx + q * (w / 2 + 20) - 13, y - 2, cx + q * (w / 2 + 20) + 13, y + h + 2], fill=[(38, 84, 66), 0, (120, 36, 40), 0, (44, 70, 110), 0, (92, 66, 44), 0, (104, 112, 92), 0, (30, 56, 84), 0, (110, 84, 52), 0, (58, 72, 60), 0, (52, 88, 92), 0, (128, 50, 38), 0, (70, 78, 88), 0, (48, 92, 62), 0][n])
        if name is None:
            home(d, n, wood, stone, glass, lit, frame, beam)
            atlas.paste(cell, ((n % 4) * 512, (n // 4) * 640)); continue
        shop = [(24, 60, 48), (176, 40, 36), (30, 48, 104), (150, 84, 30), (66, 40, 72), (20, 76, 120), (110, 30, 36), (30, 110, 70),
                (150, 30, 34), (34, 64, 58), (186, 132, 34), (128, 52, 92), (40, 44, 60), (92, 70, 46), (78, 42, 28), (44, 98, 108)][n]
        d.rectangle([0, 442, 511, 490], fill=shop)
        d.text((256, 466), name, font=fit(d, name, ARCHIVO, 40, 460), fill=(246, 230, 180), anchor="mm")
        d.rectangle([26, 502, 330, 612], fill=(70, 62, 54)); d.rectangle([34, 508, 322, 604], fill=(244, 208, 132)); d.rectangle([174, 502, 182, 612], fill=shop)
        if n < 8:
            for q in range(7): d.ellipse([48 + q * 38, 566, 74 + q * 38, 596], fill=[(150, 84, 40), (206, 150, 70), (120, 46, 40)][(q + n) % 3])
        else: wares(d, n - 8)
        d.rectangle([366, 498, 484, 639], fill=frame); d.rectangle([376, 508, 474, 639], fill=tuple(int(c * .75) for c in shop)); d.rectangle([388, 520, 462, 572], fill=(244, 208, 132))
        d.rectangle([0, 618, 360, 639], fill=tuple(int(c * .6) for c in stone))
        atlas.paste(cell, ((n % 4) * 512, (n // 4) * 640))
    atlas.resize((1024, 1920), Image.LANCZOS).save(os.path.join(OUT, "ard_fronts.png"))


arches(); boards(); fronts()
