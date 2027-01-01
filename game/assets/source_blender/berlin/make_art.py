#!/usr/bin/env python3
"""Banners of the invented six-day race "6 Tage Berlin" and the food stalls of the Berlin
stadium. Everything is drawn here; no logo of the real event or of its sponsors is used.

    python3 make_art.py      (needs Pillow; writes to game/assets/boarding and game/assets/kiosks)

The board of Wielerprono uses the logo from ../ardennes/make_works.py (numpy, cairocffi, cv2).
"""
import sys
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

GAME = Path(__file__).resolve().parents[3]
FONT = str(GAME / "assets/fonts/Saira-BlackItalic.ttf")
SMALL = str(GAME / "assets/fonts/Inter-SemiBoldItalic.otf")
W, H = 2172, 724  # Same size as the other boarding banners.
S = 2  # Drawn at twice the size, then reduced.
SLANT = 0.21  # Lean of the typeface.


def oval(cx, cy, half_w, half_h, straight, steps=64):
    """Outline of a track: two straights and two half circles, leaning like the letters."""
    points = []
    for i in range(steps + 1):
        a = -pi / 2 + pi * i / steps
        points.append((cx + straight + (half_w - straight) * cos(a), cy + half_h * sin(a)))
    for i in range(steps + 1):
        a = pi / 2 + pi * i / steps
        points.append((cx - straight + (half_w - straight) * cos(a), cy + half_h * sin(a)))
    return [(x - (y - cy) * SLANT, y) for x, y in points]


def bear(draw, cx, cy, r, fur, helmet, visor, line):
    """Head of the Berlin bear with an aero helmet."""
    def disc(x, y, rx, ry, fill):
        draw.ellipse([x - rx, y - ry, x + rx, y + ry], fill=fill)
    for side in (-1, 1):
        disc(cx + side * r * 0.82, cy - r * 0.42, r * 0.34, r * 0.34, fur)
        disc(cx + side * r * 0.82, cy - r * 0.42, r * 0.18, r * 0.18, visor)
    disc(cx, cy, r, r * 0.95, fur)
    draw.pieslice([cx - r * 1.04, cy - r * 1.22, cx + r * 1.04, cy + r * 0.86], 180, 360, fill=helmet)
    draw.rectangle([cx - r * 1.04, cy - r * 0.20, cx + r * 1.04, cy - r * 0.13], fill=helmet)
    for k in (-0.34, 0.0, 0.34):
        w = r * 0.055
        draw.polygon([(cx + r * k - w, cy - r * 1.02), (cx + r * k + w, cy - r * 1.02), (cx + r * k * 1.5 + w, cy - r * 0.34), (cx + r * k * 1.5 - w, cy - r * 0.34)], fill=line)
    draw.rounded_rectangle([cx - r * 0.84, cy - r * 0.16, cx + r * 0.84, cy + r * 0.26], r * 0.2, fill=visor)
    draw.polygon([(cx - r * 0.62, cy - r * 0.08), (cx - r * 0.30, cy - r * 0.08), (cx - r * 0.48, cy + r * 0.18), (cx - r * 0.68, cy + r * 0.18)], fill=line)
    disc(cx, cy + r * 0.55, r * 0.42, r * 0.33, line)
    disc(cx, cy + r * 0.42, r * 0.16, r * 0.11, visor)
    draw.arc([cx - r * 0.22, cy + r * 0.44, cx + r * 0.22, cy + r * 0.78], 20, 160, fill=visor, width=max(2, int(r * 0.06)))


def banner(name, back, ink, accent, second, tagline):
    image = Image.new("RGB", (W * S, H * S), back)
    draw = ImageDraw.Draw(image)
    w, h = W * S, H * S
    # The track around the six: lane lines, as in the o of Vélodrome.
    cx, cy = w * 0.205, h * 0.50
    draw.polygon(oval(cx, cy, w * 0.166, h * 0.375, w * 0.040), fill=accent)
    draw.polygon(oval(cx, cy, w * 0.157, h * 0.349, w * 0.040), fill=second)
    draw.polygon(oval(cx, cy, w * 0.149, h * 0.325, w * 0.040), fill=accent)
    draw.polygon(oval(cx, cy, w * 0.129, h * 0.266, w * 0.040), fill=back)
    six = ImageFont.truetype(FONT, int(h * 0.60))
    box = draw.textbbox((0, 0), "6", font=six)
    draw.text((cx - (box[0] + box[2]) / 2, cy - (box[1] + box[3]) / 2), "6", font=six, fill=ink)
    # Lettering, ranged left along the slant.
    x = w * 0.405
    big = ImageFont.truetype(FONT, int(h * 0.415))
    draw.text((x + h * 0.068, h * 0.022), "TAGE", font=big, fill=ink)
    bear(draw, w * 0.850, h * 0.265, h * 0.150, "#8a5a34", accent, "#1b2130", "#fff6e8")
    draw.text((x, h * 0.335), "BERLIN", font=big, fill=ink)
    small = ImageFont.truetype(SMALL, int(h * 0.088))
    draw.text((x + h * 0.012, h * 0.822), tagline, font=small, fill=ink)
    # Speed lines run out of the picture.
    for i, y in enumerate((0.885, 0.925)):
        draw.polygon([(0, h * y), (w * (0.215 - i * 0.05), h * y), (w * (0.215 - i * 0.05) - h * 0.005, h * (y + 0.018)), (0, h * (y + 0.018))], fill=accent)
    image.resize((W, H), Image.LANCZOS).save(GAME / "assets/boarding" / name, optimize=True)


def stall(name, back, ink, accent, title, line):
    image = Image.new("RGB", (W * S, H * S), back)
    draw = ImageDraw.Draw(image)
    w, h = W * S, H * S
    # A sausage lying in a banked bend.
    cx, cy, r = w * 0.155, h * 0.60, h * 0.30
    draw.arc([cx - r, cy - r, cx + r, cy + r], 180, 360, fill=ink, width=int(h * 0.17))
    for a in (180, 360):
        x, y = cx + (r - h * 0.085) * cos(a * pi / 180), cy
        draw.ellipse([x - h * 0.085, y - h * 0.085, x + h * 0.085, y + h * 0.085], fill=ink)
    inner = r - h * 0.085
    last = None
    for i in range(41):
        a = pi + pi * i / 40
        p = (cx + (inner + (h * 0.034 if i % 4 < 2 else -h * 0.034)) * cos(a), cy + (inner + (h * 0.034 if i % 4 < 2 else -h * 0.034)) * sin(a))
        if last: draw.line([last, p], fill=accent, width=int(h * 0.030))
        last = p
    for k in range(3):
        y = h * (0.78 + 0.05 * k)
        draw.polygon([(w * 0.045 + k * h * 0.05, y), (w * 0.275 - k * h * 0.03, y), (w * 0.275 - k * h * 0.03 - h * 0.006, y + h * 0.020), (w * 0.045 + k * h * 0.05, y + h * 0.020)], fill=accent)
    size = int(h * 0.40)
    while True:
        big = ImageFont.truetype(FONT, size)
        if draw.textlength(title, font=big) < w * 0.655: break
        size -= 4
    draw.text((w * 0.315, h * 0.44), title, font=big, fill=ink, anchor="lm")
    small = ImageFont.truetype(SMALL, int(h * 0.105))
    draw.text((w * 0.318, h * 0.76), line, font=small, fill=accent, anchor="lm")
    image.resize((W, H), Image.LANCZOS).save(GAME / "assets/kiosks" / name, optimize=True)


def wielerprono(name):
    """The header of 2003, as it has always been. Only the logo, on purpose: no jokes here."""
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "ardennes"))
    from make_works import header, logo
    image = header(W, H)
    word = logo(262)
    if word.width > W * 0.92: word = logo(262 * W * 0.92 / word.width)
    image.paste(word, (int((W - word.width) / 2), int(H * 0.40 - word.height / 2)), word)
    image.save(GAME / "assets/boarding" / name, optimize=True)


TAGLINE = "Virtuelle Bahn. Echte Watt."
banner("sechs-tage-berlin-magenta.png", "#c8106e", "#ffffff", "#ffd23c", "#7c0a4c", TAGLINE)
banner("sechs-tage-berlin-weiss.png", "#f7f5f0", "#1b2130", "#c8106e", "#f0a92c", TAGLINE)
banner("sechs-tage-berlin-nacht.png", "#11161f", "#ffffff", "#31c48d", "#c8106e", TAGLINE)
stall("kurvenwurst.png", "#8e1f1a", "#fff1d6", "#ffc531", "KURVENWURST", "Currywurst mit 45 Grad Neigung.")
wielerprono("wielerprono-boarding.png")
