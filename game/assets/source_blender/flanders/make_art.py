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


def lion(d, ox, oy, k, ink=INK, claw=RED):
    """Rampant lion facing the pole, 100 x 120 units."""
    P = lambda x, y: (ox + x * k, oy + y * k)

    def limb(points, widths, colour=ink):
        for (a, wa), (b, wb) in zip(zip(points, widths), zip(points[1:], widths[1:])):
            for i in range(25):
                t = i / 24
                x, y, r = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, wa + (wb - wa) * t
                d.ellipse([*P(x - r, y - r), *P(x + r, y + r)], fill=colour)

    def paw(x, y, angle):
        for turn in (-0.55, 0.0, 0.55):
            a = angle + turn
            tip = (x + math.cos(a) * 9.5, y + math.sin(a) * 9.5)
            side = (math.cos(a + 1.57) * 1.9, math.sin(a + 1.57) * 1.9)
            base = (x + math.cos(a) * 3, y + math.sin(a) * 3)
            d.polygon([P(*tip), P(base[0] + side[0], base[1] + side[1]), P(base[0] - side[0], base[1] - side[1])], fill=claw)
            limb([(x, y), (x + math.cos(a) * 4.4, y + math.sin(a) * 4.4)], [3.4, 2.5])

    # tail: up behind the back, curling out with a tuft
    limb([(63, 86), (76, 88), (84, 78), (82, 64), (75, 52), (77, 38), (86, 28)], [3.2, 2.8, 2.6, 2.6, 2.6, 2.6, 3.4])
    for a in (-2.2, -1.5, -0.8, -0.1): limb([(86, 27), (86 + math.cos(a) * 12, 27 + math.sin(a) * 12)], [3.6, 0.5])
    limb([(82, 66), (91, 60)], [2.4, 0.5]); limb([(76, 47), (68, 42)], [2.4, 0.5])
    # hind legs
    limb([(56, 84), (66, 95), (58, 104), (63, 113), (53, 115)], [10.5, 7.0, 4.2, 3.8, 3.4]); paw(53, 115, math.pi)
    limb([(50, 82), (40, 90), (28, 90), (27, 101), (18, 103)], [9.5, 6.6, 4.4, 3.6, 3.4]); paw(18, 103, math.pi * 0.95)
    # body
    limb([(55, 84), (53, 68), (47, 52), (45, 40)], [11.0, 8.2, 11.5, 10.5])
    # fore legs
    limb([(42, 50), (30, 56), (20, 49), (12, 52)], [7.4, 5.0, 3.8, 3.4]); paw(12, 52, math.pi * 1.02)
    limb([(40, 42), (28, 38), (21, 26), (12, 22)], [7.2, 4.8, 3.8, 3.4]); paw(12, 22, math.pi * 1.15)
    # mane and head
    for i in range(9):
        a = -1.9 + i * 0.42
        limb([(46, 28), (46 + math.cos(a) * 19, 28 + math.sin(a) * 19)], [8.0, 0.8])
    limb([(46, 26), (40, 20)], [12.0, 9.0])
    limb([(38, 18), (28, 18)], [7.4, 4.6])           # muzzle
    limb([(37, 25), (29, 27)], [4.4, 2.2])           # jaw
    d.polygon([P(33, 22.4), P(20, 25.5), P(24, 22.4), P(18, 21.0), P(33, 21.0)], fill=claw)
    limb([(46, 10), (49, 3)], [3.4, 1.0]); limb([(39, 9), (39, 3)], [2.8, 0.8])
    d.ellipse([*P(34.4, 13.6), *P(37.4, 16.6)], fill=YELLOW)


def flag():
    big = Image.new("RGB", (1536, 1024), YELLOW)
    lion(ImageDraw.Draw(big), 330, 52, 7.7)
    big.resize((384, 256), Image.LANCZOS).save(os.path.join(OUT, "flag_flanders.png"))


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
    lion(d, 60, y + 10, 1.95, YELLOW); lion(d, 1790, y + 10, 1.95, YELLOW)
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


def fronts():
    """Eight gables from Ghent, 512 x 1024 each: 6 m wide, 12 m high. Sky is transparent."""
    atlas = Image.new("RGBA", (2048, 2048), (0, 0, 0, 0))
    r = random.Random(1540)
    skins = [((150, 74, 52), (226, 214, 188)), ((206, 196, 170), (240, 234, 218)), ((122, 58, 44), (214, 200, 172)), ((186, 160, 118), (236, 226, 202)),
             ((164, 88, 58), (230, 220, 198)), ((92, 84, 80), (206, 198, 182)), ((196, 178, 140), (238, 230, 212)), ((138, 66, 50), (222, 208, 182))]
    for n, (wall, stone) in enumerate(skins):
        cell = Image.new("RGBA", (512, 1024), (0, 0, 0, 0))
        d = ImageDraw.Draw(cell)
        eave = 400 if n % 3 != 1 else 440
        d.rectangle([6, eave, 505, 1023], fill=wall)
        if n in (1, 5):  # bell gable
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
        shop = [(24, 60, 48), (120, 30, 36), (30, 48, 104), (60, 44, 34)][n % 4]
        d.rectangle([6, top - 34, 505, 1023], fill=shop)
        name = ["FRITUUR", "BRUIN CAFÉ", "FIETSEN", "CUBERDONS", "BAKKER", "'T SPINNEWIEL", "WIELERCAFÉ", "MOSTERD"][n]
        d.text((256, top - 14), name, font=fit(d, name, ARCHIVO, 40, 440), fill=(240, 224, 170), anchor="mm")
        d.rectangle([34, top + 14, 304, 1000], fill=(74, 88, 96)); d.rectangle([40, top + 20, 298, 994], fill=(214, 190, 128))
        d.rectangle([160, top + 14, 168, 1000], fill=shop)
        d.rectangle([346, top + 14, 470, 1023], fill=frame); d.rectangle([356, top + 24, 460, 1023], fill=tuple(int(c * .7) for c in shop))
        d.rectangle([370, top + 34, 446, top + 92], fill=glass)
        atlas.paste(cell, ((n % 4) * 512, (n // 4) * 1024))
    atlas.resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, "gent_fronts.png"))


flag(); arches(); boards(); fronts()
