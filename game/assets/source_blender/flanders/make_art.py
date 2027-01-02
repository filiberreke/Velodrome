"""Artwork along the road to Ghent: arches, boards, stepped gables and the lion flag.

    python3 make_art.py <folder>          (needs Pillow and numpy)
"""
import math, os, random, sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../roubaix_tour"))
from make_textures import SAIRA, INTER, ARCHIVO, fit, star, pave, window  # same hand, same letters

OUT = sys.argv[1]
YELLOW, INK, WHITE, NAVY, RED = (250, 206, 22), (24, 25, 27), (246, 244, 234), (18, 38, 104), (208, 30, 44)


def lion(d, ox, oy, k, ink=INK, claw=RED, field=YELLOW):
    """The lion of the Flemish flag, facing the pole, in 100 x 120 units: a lion rampant, armed
    and langued gules. Tongue and claws are red and large enough to be seen from the road: a lion
    that is black all over is another flag, and we do not want that one."""
    def curve(points, widths, colour):
        """A stroke through all points (Catmull-Rom) whose width changes along the way."""
        p = [points[0]] + list(points) + [points[-1]]
        for i in range(len(points) - 1):
            a, b, c, e = p[i:i + 4]
            for j in range(41):
                t = j / 40
                x, y = (0.5 * (2 * b[n] + (c[n] - a[n]) * t + (2 * a[n] - 5 * b[n] + 4 * c[n] - e[n]) * t * t + (3 * b[n] - a[n] - 3 * c[n] + e[n]) * t ** 3) for n in (0, 1))
                r = widths[i] + (widths[i + 1] - widths[i]) * t
                d.ellipse([ox + (x - r) * k, oy + (y - r) * k, ox + (x + r) * k, oy + (y + r) * k], fill=colour)

    def paw(x, y, angle):
        for turn in (-0.75, -0.05, 0.65):
            a = angle + turn
            q = lambda l, s: (x + math.cos(a) * l - math.sin(a) * s, y + math.sin(a) * l + math.cos(a) * s)
            curve([q(5.0, 0), q(8.6, 0.2), q(12.0, 2.2)], [2.5, 1.9, 0.35], claw)
            curve([(x, y), q(5.2, -0.2)], [3.3, 2.7], ink)

    # Tail: up behind the back, with tufts.
    curve([(60, 86), (72, 93), (84, 87), (86, 74), (78, 62), (74, 50), (79, 38), (87, 30)], [4.2, 3.3, 3.0, 3.0, 3.0, 2.9, 3.0, 3.6], ink)
    for tuft in ([(86, 32), (78, 27), (76, 17)], [(87, 31), (84, 21), (87, 10)], [(87, 31), (92, 23), (98, 16)], [(86, 33), (93, 32), (99, 28)]): curve(tuft, [3.8, 3.3, 0.4], ink)
    curve([(82, 67), (89, 63), (92, 56)], [2.8, 2.3, 0.4], ink)
    curve([(75, 53), (68, 50), (65, 43)], [2.8, 2.2, 0.4], ink)
    # The leg it stands on, and the one in the air.
    curve([(57, 82), (67, 92), (61, 102), (64, 111), (56, 114)], [11.0, 8.2, 4.8, 4.0, 3.8], ink)
    paw(55, 113.5, math.pi)
    curve([(64, 100), (70, 103), (72, 109)], [3.0, 2.0, 0.3], ink)
    curve([(52, 82), (41, 85), (31, 92), (29, 101), (22, 103)], [10.0, 8.0, 5.0, 3.9, 3.7], ink)
    paw(21, 102.5, math.pi * 0.98)
    curve([(33, 92), (36, 99), (34, 104)], [3.0, 1.8, 0.3], ink)
    # Trunk.
    curve([(56, 83), (55, 70), (50, 57), (46, 44), (46, 30)], [11.5, 8.6, 10.8, 12.4, 10.5], ink)
    # Fore legs.
    curve([(44, 55), (34, 62), (23, 60), (15, 64)], [8.6, 6.0, 4.3, 3.8], ink)
    paw(14, 64, math.pi * 0.96)
    curve([(33, 63), (32, 70), (27, 73)], [3.2, 2.0, 0.3], ink)
    curve([(42, 45), (31, 47), (22, 41), (14, 38)], [8.4, 5.8, 4.3, 3.8], ink)
    paw(13, 37.5, math.pi * 1.08)
    curve([(30, 48), (26, 53), (20, 54)], [3.0, 1.8, 0.3], ink)
    # Mane.
    for lock in ([(48, 12), (52, 6), (60, 4)], [(51, 15), (59, 12), (67, 14)], [(53, 21), (62, 20), (70, 25)], [(54, 28), (63, 30), (69, 37)],
                 [(54, 36), (62, 40), (66, 48)], [(54, 44), (60, 50), (62, 58)], [(38, 36), (34, 39), (29, 38)]):
        curve(lock, [5.6, 3.9, 0.4], ink)
    # Head: ear, skull, open mouth.
    curve([(44, 12), (43, 6), (46, 1.5)], [4.0, 2.7, 0.5], ink)
    curve([(46, 24), (42, 17)], [11.5, 9.6], ink)
    curve([(41, 14.5), (34, 14.2), (29, 15.6)], [8.0, 6.7, 6.0], ink)
    curve([(27.5, 12.0), (25.2, 12.6)], [2.8, 2.4], ink)  # nose
    curve([(42, 28), (35, 32.0), (29.5, 32.2)], [6.0, 4.3, 3.2], ink)
    curve([(31, 33), (29.5, 37), (31, 41)], [2.6, 1.8, 0.3], ink)  # beard
    # Tongue.
    curve([(36, 25.2), (30, 25.4), (22.5, 27.0), (16.5, 23.6), (12.5, 25.4)], [2.5, 2.7, 2.7, 2.2, 0.4], claw)
    # Lines in the colour of the field, so that it does not become a blot.
    curve([(36.6, 12.6), (37.4, 12.4)], [1.7, 1.7], field)
    curve([(37.0, 12.7), (37.2, 12.7)], [0.75, 0.75], ink)
    curve([(33.8, 9.6), (37.5, 8.2), (41.5, 9.4)], [0.3, 0.7, 0.3], field)
    for line in ([(49, 26), (54, 33), (54, 42)], [(44, 34), (49, 41), (48, 49)], [(40, 52), (47, 55), (51, 62)], [(47, 79), (52, 86), (51, 93)]):
        curve(line, [0.35, 0.75, 0.3], field)


def flag():
    big = Image.new("RGB", (3072, 2048), YELLOW)
    lion(ImageDraw.Draw(big), 1536 - 54 * 16.0, 1024 - 60.5 * 16.0, 16.0)
    big.resize((768, 512), Image.LANCZOS).save(os.path.join(OUT, "flag_flanders.png"))


def arches():
    """Rows of 2048 x 256, like roubaix_tour/arches.png; bottom row: leg patterns."""
    atlas = Image.new("RGB", (2048, 2048), INK)
    d = ImageDraw.Draw(atlas)
    climbs = [("OUDE KWAREMONT", "11 %"), ("PATERBERG", "20 %"), ("KOPPENBERG", "22 %"), ("NOKEREBERG", "7 %"), ("TIEGEMBERG", "9 %")]
    for row, (name, steep) in enumerate(climbs):
        y = row * 256
        d.rectangle([0, y, 2047, y + 255], fill=YELLOW)
        for x in (150, 1898):
            d.polygon([(x - 104, y + 214), (x + 104, y + 214), (x + 104, y + 96)], fill=INK)
            d.text((x - 6, y + 74), steep, font=ImageFont.truetype(SAIRA, 88), fill=INK, anchor="mm")
        d.rectangle([300, y, 1747, y + 78], fill=INK)
        d.text((1024, y + 38), "VLAANDERENS SCHOONSTE HELLINGEN", font=ImageFont.truetype(SAIRA, 58), fill=YELLOW, anchor="mm")
        d.text((1024, y + 166), name, font=fit(d, name, SAIRA, 176, 1400), fill=INK, anchor="mm")
    y = 5 * 256
    d.rectangle([0, y, 2047, y + 255], fill=NAVY)
    d.text((1024, y + 118), "GENT  ·  'T KUIPKE", font=ImageFont.truetype(SAIRA, 190), fill=WHITE, anchor="mm")
    d.rectangle([0, y + 226, 2047, y + 255], fill=YELLOW)
    y = 6 * 256
    d.rectangle([0, y, 2047, y + 255], fill=INK)
    side = Image.new("RGB", (222 * 4, 240 * 4), YELLOW)
    lion(ImageDraw.Draw(side), (111 - 54 * 1.85) * 4, (120 - 60.5 * 1.85) * 4, 1.85 * 4)
    for x in (32, 1794): atlas.paste(side.resize((222, 240), Image.LANCZOS), (x, y + 8))
    d.text((1024, y + 128), "WELKOM IN VLAANDEREN", font=fit(d, "WELKOM IN VLAANDEREN", SAIRA, 176, 1440), fill=YELLOW, anchor="mm")
    for i, (back, ink) in enumerate([(YELLOW, INK), (INK, YELLOW), (NAVY, (30, 54, 132)), (RED, (150, 18, 30))]):
        pave(d, [i * 512, 7 * 256, i * 512 + 511, 2047], back, ink, 60 + i, 34)
    atlas.save(os.path.join(OUT, "hill_arches.png"))


def boards():
    atlas = Image.new("RGB", (1024, 1024), WHITE)
    d = ImageDraw.Draw(atlas)
    items = [("VÉLODROME", (0, 98, 197), WHITE, SAIRA), ("WielerPraat", WHITE, NAVY, INTER), ("PELOTON PREDICTOR", (22, 120, 92), WHITE, SAIRA),
             ("EUROMAX CYCLING", NAVY, (250, 190, 30), INTER), ("SJAMPANJE", (24, 62, 46), (226, 206, 150), SAIRA), ("GENT", NAVY, WHITE, SAIRA),
             ("TOUR D'AMBIANCE", (236, 98, 42), WHITE, SAIRA), ("ROUBAIX - GENT", YELLOW, INK, SAIRA),
             ("BERGOP!", WHITE, RED, ARCHIVO), ("KOM OP HÉ!", (238, 234, 218), (24, 60, 150), ARCHIVO), ("STOEMPEN!", WHITE, INK, ARCHIVO), ("NOG 1 BOCHT*", YELLOW, INK, ARCHIVO),
             ("FRITEN BOVEN", (238, 234, 218), (150, 82, 16), ARCHIVO), ("TRAP DEUR!", WHITE, (26, 120, 60), ARCHIVO), ("ONS MA KIJKT", (238, 234, 218), (176, 34, 130), ARCHIVO), ("* GELOGEN", YELLOW, INK, ARCHIVO)]
    for i, (text, back, ink, face) in enumerate(items):
        x, y = (i % 2) * 512, (i // 2) * 128
        d.rectangle([x, y, x + 511, y + 127], fill=back)
        d.text((x + 256, y + 64), text, font=fit(d, text, face, 92, 468), fill=ink, anchor="mm")
    atlas.save(os.path.join(OUT, "hill_boards.png"))


def home(d, n, wall, stone, frame, glass, top):
    """A ground floor without a shop: front door, two tall windows with curtains, a plinth of blue stone and a bicycle against the wall now and then."""
    d.rectangle([6, top - 40, 505, top - 29], fill=stone)
    d.rectangle([6, 978, 505, 1023], fill=(112, 116, 120))
    flip = n % 2 == 1; X = lambda a, b: (512 - b, 512 - a) if flip else (a, b)
    paint = [(34, 66, 54), (120, 36, 40), (40, 56, 96), (70, 50, 38), (224, 218, 204), (28, 32, 36), (92, 112, 124), (150, 108, 50)][n % 8]
    for cx in (96, 236):
        a, b = X(cx - 44, cx + 44)
        d.rectangle([a - 9, top - 14, b + 9, 966], fill=stone); d.rectangle([a, top - 2, b, 956], fill=frame)
        for k in (0, 1):
            d.rectangle([a + 5 + k * 44, top + 3, a + 40 + k * 44, top + 30], fill=glass); d.rectangle([a + 5 + k * 44, top + 36, a + 40 + k * 44, 951], fill=glass)
        for q, s in ((a + 5, 1), (b - 5, -1)): d.polygon([(q, top + 3), (q + s * 30, top + 3), (q + s * 12, 951), (q, 951)], fill=(222, 218, 206))
        if n % 3 == 0:
            d.rectangle([a - 2, 940, b + 2, 958], fill=(96, 66, 46))
            for k in range(8): d.ellipse([a + k * 11, 926 + (k * 5) % 8, a + 13 + k * 11, 940 + (k * 5) % 8], fill=[(206, 58, 62), (80, 118, 56), (236, 232, 220)][(k + n) % 3])
    a, b = X(360, 460); shade = tuple(int(c * .7) for c in paint)
    d.rectangle([a - 12, top - 20, b + 12, 1023], fill=stone); d.rectangle([a, top - 6, b, 1023], fill=paint)
    if n % 4 == 0: d.pieslice([a - 12, top - 62, b + 12, top + 24], 180, 360, fill=stone); d.pieslice([a, top - 50, b, top + 16], 180, 360, fill=glass)
    d.rectangle([a + 8, top, b - 8, top + 28], fill=glass); d.rectangle([a + 12, top + 40, b - 12, top + 92], outline=shade, width=4); d.rectangle([a + 12, top + 102, b - 12, 1006], outline=shade, width=4)
    k = a + 14 if flip else b - 14; d.ellipse([k - 5, top + 92, k + 5, top + 102], fill=(220, 190, 96)); d.rectangle([a - 18, 1012, b + 18, 1023], fill=(150, 152, 152))


def fronts():
    """Twenty gables from Ghent, 512 x 1024 each: 6 m wide, 12 m high. Twelve shops, and eight houses where people
    just live. Sky is transparent."""
    atlas = Image.new("RGBA", (2048, 5120), (0, 0, 0, 0))
    r = random.Random(1540)
    skins = [((150, 74, 52), (226, 214, 188)), ((206, 196, 170), (240, 234, 218)), ((122, 58, 44), (214, 200, 172)), ((186, 160, 118), (236, 226, 202)),
             ((164, 88, 58), (230, 220, 198)), ((92, 84, 80), (206, 198, 182)), ((196, 178, 140), (238, 230, 212)), ((138, 66, 50), (222, 208, 182)),
             ((176, 104, 70), (236, 226, 204)), ((224, 216, 198), (178, 170, 152)), ((108, 62, 52), (216, 204, 180)), ((170, 148, 112), (240, 232, 212)),
             ((214, 204, 180), (156, 148, 132)), ((156, 82, 60), (228, 216, 192)), ((196, 168, 118), (240, 230, 206)), ((98, 88, 82), (212, 204, 188)),
             ((232, 226, 212), (168, 160, 146)), ((130, 62, 46), (224, 210, 184)), ((180, 120, 84), (238, 228, 206)), ((148, 138, 124), (230, 222, 204))]
    for n, (wall, stone) in enumerate(skins):
        cell = Image.new("RGBA", (512, 1024), (0, 0, 0, 0))
        d = ImageDraw.Draw(cell)
        eave = 400 if n % 3 != 1 or n >= 12 else 440
        d.rectangle([6, eave, 505, 1023], fill=wall)
        if n in (1, 5, 9, 14, 17):  # bell gable
            pts = [(6, eave)]
            for i in range(25):
                t = i / 24
                pts.append((6 + 170 * t + 24 * math.sin(t * math.pi * 2), eave - 250 * t ** 0.8))
            pts += [(200, 120), (256, 84), (312, 120)]
            pts += [(512 - x, y) for x, y in reversed(pts[:26])]
            d.polygon(pts, fill=wall)
            d.line(pts, fill=stone, width=14, joint="curve")
        else:
            steps, x, y = 7, 6, eave
            for i in range(steps):
                w, h = 236 / steps, (eave - 60) / steps
                d.rectangle([x, y - h, 511 - x, y + 2], fill=wall)
                d.rectangle([x - 5, y - h - 9, x + w + 3, y - h + 5], fill=stone)
                d.rectangle([508 - x - w, y - h - 9, 516 - x, y - h + 5], fill=stone)
                x += w; y -= h
            d.rectangle([240, y - 26, 271, y], fill=stone)
        mask = cell.getchannel("A")
        px = cell.load()
        for _ in range(9000):  # brick courses, worn
            x, y = r.randrange(6, 500), r.randrange(30, 1020) // 9 * 9
            if px[x, y][3] and px[x, y][:3] == wall:
                k = r.uniform(.86, 1.12)
                d.rectangle([x, y, min(x + 17, 505), y + 6], fill=tuple(min(255, int(c * k)) for c in wall))
        cell.putalpha(mask)
        frame, glass = (234, 230, 216), (52, 66, 78)
        rows = [(eave - 150, 2, 66, 110), (eave + 40, 3, 84, 150), (eave + 250, 3, 84, 150)]
        for y, count, w, h in rows:
            for i in range(count):
                cx = 256 + (i - (count - 1) / 2) * (118 if count == 2 else 146)
                d.rectangle([cx - w / 2 - 9, y - 12, cx + w / 2 + 9, y + h + 10], fill=stone)
                if n % 2 == 0: d.pieslice([cx - w / 2 - 9, y - 46, cx + w / 2 + 9, y + 22], 180, 360, fill=stone)
                d.rectangle([cx - w / 2, y, cx + w / 2, y + h], fill=frame)
                for a, b in ((0, 0), (1, 0), (0, 1), (1, 1)):
                    d.rectangle([cx - w / 2 + 5 + a * w / 2, y + 5 + b * h * .5, cx - 4 + a * w / 2, y + h * .5 - 4 + b * h * .5], fill=glass)
                d.line([cx - w / 2 + 8, y + h * .42, cx - 8, y + 10], fill=(96, 116, 130), width=4)
        for y in (eave + 18, eave + 222): d.rectangle([6, y - 6, 505, y + 5], fill=stone)
        top = 1023 - 176
        if n >= 12:
            home(d, n, wall, stone, frame, glass, top)
            atlas.paste(cell, ((n % 4) * 512, (n // 4) * 1024)); continue
        shop = [(24, 60, 48), (120, 30, 36), (30, 48, 104), (60, 44, 34)][n % 4] if n < 8 else [(38, 64, 84), (196, 132, 30), (122, 42, 84), (34, 34, 40)][n - 8]
        d.rectangle([6, top - 34, 505, 1023], fill=shop)
        name = ["FRITUUR", "BRUIN CAFÉ", "FIETSEN", "CUBERDONS", "BAKKER", "'T SPINNEWIEL", "WIELERCAFÉ", "MOSTERD", "BOEKEN", "KAASHUIS", "KAPPER", "PLATENZAAK"][n]
        d.text((256, top - 14), name, font=fit(d, name, ARCHIVO, 40, 440), fill=(240, 224, 170), anchor="mm")
        d.rectangle([34, top + 14, 304, 1000], fill=(74, 88, 96)); d.rectangle([40, top + 20, 298, 994], fill=(214, 190, 128))
        if n >= 8:  # Books, cheese, wigs and records.
            for q in range(6):
                x, y = 50 + q * 42, 990
                if n == 8: d.rectangle([x, y - 62 + q * 7 % 24, x + 14, y], fill=[(140, 40, 44), (38, 74, 110), (52, 96, 70)][q % 3]); d.rectangle([x + 16, y - 50, x + 30, y], fill=[(206, 150, 70), (90, 60, 90)][q % 2])
                elif n == 9: d.pieslice([x - 4, y - 40, x + 38, y + 20], 180 + 40 * (q % 2), 360, fill=[(226, 168, 50), (240, 214, 140)][q % 2])
                elif n == 10 and q % 2 == 0: d.ellipse([x + 6, y - 64, x + 42, y - 22], fill=(228, 190, 160)); d.pieslice([x, y - 74, x + 48, y - 24], 180, 360, fill=[(60, 40, 30), (176, 110, 50), (150, 50, 36)][q // 2]); d.rectangle([x + 16, y - 24, x + 32, y], fill=(238, 234, 222))
                elif n == 11: d.ellipse([x, y - 44 - 40 * (q % 2), x + 38, y - 6 - 40 * (q % 2)], fill=(28, 28, 32)); d.ellipse([x + 12, y - 32 - 40 * (q % 2), x + 26, y - 18 - 40 * (q % 2)], fill=[(206, 60, 50), (226, 180, 60), (70, 130, 160)][q % 3])
        d.rectangle([160, top + 14, 168, 1000], fill=shop)
        d.rectangle([346, top + 14, 470, 1023], fill=frame); d.rectangle([356, top + 24, 460, 1023], fill=tuple(int(c * .7) for c in shop))
        d.rectangle([370, top + 34, 446, top + 92], fill=glass)
        atlas.paste(cell, ((n % 4) * 512, (n // 4) * 1024))
    atlas.resize((1024, 2560), Image.LANCZOS).save(os.path.join(OUT, "gent_fronts.png"))


flag(); arches(); boards(); fronts()
