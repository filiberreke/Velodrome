"""The four outfits of the road outside the stadium: a woollen retro shirt built on the
Vélodrome wordmark for the player, and three rivals in colours that everyone recognises.
The shirts carry the names of the game's own world, no real sponsors or team marks.

python3 build_kits.py      (needs cairocffi, numpy, Pillow and fonttools)

Layout: UV-v1 of make_national_kits.py. On the shirt u runs to the LEFT when you look at the
cloth (not so on the legs), so that part is drawn mirrored: lettering reads normally.
"""
from pathlib import Path
import math
import cairocffi as cairo
import numpy as np
from PIL import Image
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1]
OUT = ASSETS / 'roubaix_tour/kits'
S = 2048
REGIONS = {'torso': (.02, .52, .60, .98), 'sleeve_L': (.62, .52, .78, .98), 'sleeve_R': (.80, .52, .96, .98),
           'shorts_L': (.02, .02, .30, .48), 'shorts_R': (.32, .02, .60, .48)}
WAIST = .20  # Below this height the torso cell is covered by the shorts.
HEM = .56    # Short sleeves end here.
RAINBOW = ['#1f6fc4', '#e3262e', '#17181b', '#f8cf1d', '#1f9a4c']  # From top to bottom.


class Font:
    def __init__(self, path):
        self.font = TTFont(path)
        self.glyphs, self.cmap = self.font.getGlyphSet(), self.font.getBestCmap()
        self.cap = self.font['OS/2'].sCapHeight or 700

    def path(self, ctx, text, spacing=0.0):
        """Adds the outline, baseline at y = 0, cap height 1. Returns the width."""
        x, k = 0.0, 1.0 / self.cap
        for letter in text:
            name = self.cmap[ord(letter)]
            pen = DecomposingRecordingPen(self.glyphs)
            self.glyphs[name].draw(pen)
            at = (0.0, 0.0)
            for op, points in pen.value:
                p = [(x + a * k, b * k) for a, b in points]
                if op == 'moveTo':
                    ctx.move_to(*p[0])
                    at = p[0]
                elif op == 'lineTo':
                    ctx.line_to(*p[0])
                    at = p[0]
                elif op == 'curveTo':
                    ctx.curve_to(*p[0], *p[1], *p[2])
                    at = p[2]
                elif op == 'qCurveTo':
                    for i, c in enumerate(p[:-1]):
                        e = p[-1] if i == len(p) - 2 else ((c[0] + p[i + 1][0]) / 2, (c[1] + p[i + 1][1]) / 2)
                        ctx.curve_to(at[0] + (c[0] - at[0]) * 2 / 3, at[1] + (c[1] - at[1]) * 2 / 3,
                                     e[0] + (c[0] - e[0]) * 2 / 3, e[1] + (c[1] - e[1]) * 2 / 3, *e)
                        at = e
                else:
                    ctx.close_path()
            x += self.glyphs[name].width * k + spacing
        return x - spacing


SAIRA = Font(ASSETS / 'fonts/Saira-BlackItalic.ttf')
BLOCK = Font(HERE.parent / 'stayer/ArchivoBlack-Regular.ttf')


def rgb(value):
    return [int(value[i:i + 2], 16) / 255 for i in (1, 3, 5)]


def probe():
    return cairo.Context(cairo.ImageSurface(cairo.FORMAT_A8, 1, 1))


class Sheet:
    def __init__(self):
        self.surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S)
        self.ctx = cairo.Context(self.surface)

    def cell(self, name, centre, art):
        """art(ctx) draws around x = 0, with x to the viewer's right in turns of the body and
        y from 0 (hem) to 1 (shoulder). Repeated, so that the seams match."""
        x0, y0, x1, y1 = REGIONS[name]
        left, top, w, h = x0 * S, (1 - y1) * S, (x1 - x0) * S, (y1 - y0) * S
        turn = w / 1.5
        ctx = self.ctx
        ctx.save()
        ctx.rectangle(left - 12, top - 12, w + 24, h + 24)
        ctx.clip()
        for k in (-1, 0, 1, 2):
            ctx.save()
            ctx.translate(left + turn * (centre + k), top + h)
            ctx.scale(turn if name.startswith('shorts') else -turn, -h)
            art(ctx)
            ctx.restore()
        ctx.restore()

    def save(self, name, size, knit=0.0):
        data = np.ndarray((S, S, 4), np.uint8, self.surface.get_data()).copy()
        image = data[..., [2, 1, 0]].astype(np.float32)
        if knit > 0:  # Ribs of the knitting.
            x = np.arange(S)
            rib = np.where(x % 6 < 3, 1.0 + knit, 1.0 - knit)[None, :, None].astype(np.float32)
            image = image * rib
        alpha = np.full((S, S), 255, np.uint8)
        for cell in BOTH:  # Bare arms below the hem.
            x0, y0, x1, y1 = REGIONS[cell]
            alpha[int((1 - y0 - (y1 - y0) * HEM) * S):int((1 - y0) * S) + 12, int(x0 * S) - 12:int(x1 * S) + 12] = 0
        out = Image.fromarray(np.dstack([np.clip(image, 0, 255).astype(np.uint8), alpha]), 'RGBA')
        out.resize((size, size), Image.LANCZOS).save(OUT / name)


def band(ctx, y0, y1, color, x0=-.55, x1=.55):
    ctx.set_source_rgb(*rgb(color))
    ctx.rectangle(x0, y0, x1 - x0, y1 - y0)
    ctx.fill()


def stripes(ctx, y0, y1, colors):
    """From top to bottom, equal parts."""
    step = (y1 - y0) / len(colors)
    for i, color in enumerate(colors):
        band(ctx, y1 - (i + 1) * step - .001, y1 - i * step, color)


def lettering(ctx, font, text, x, y, height, color, wide=.44, spacing=.02):
    """Centred on (x, y), never wider than `wide` turns."""
    width = font.path(probe(), text, spacing)
    sx = min(height * 1.19, wide / width)
    ctx.save()
    ctx.translate(x - width * sx / 2, y - height / 2)
    ctx.scale(sx, height)
    ctx.new_path()
    font.path(ctx, text, spacing)
    ctx.set_source_rgb(*rgb(color))
    ctx.fill()
    ctx.restore()


def wordmark(ctx, x, y, height, ink, oval, line, cloth, wide=.44):
    """Vélodr(oval)me: the logo without its shadows, as if it were stitched on."""
    first, last, ring = SAIRA.path(probe(), 'Vélodr', -.01), SAIRA.path(probe(), 'me', -.01), 1.86
    total = first + ring + last
    sx = min(height * 1.19, wide / total)
    ctx.save()
    ctx.translate(x - total * sx / 2, y - height / 2)
    ctx.scale(sx, height)
    ctx.new_path()
    SAIRA.path(ctx, 'Vélodr', -.01)
    ctx.set_source_rgb(*rgb(ink))
    ctx.fill()
    ctx.save()
    ctx.translate(first + ring, 0)
    SAIRA.path(ctx, 'me', -.01)
    ctx.fill()
    ctx.restore()

    def track(inset, color, stroke=0.0):
        w, h = ring - .10 - 2 * inset, .80 - 2 * inset
        r, cx, cy = h / 2, first + ring / 2, .37
        ctx.new_path()
        ctx.arc(cx + w / 2 - r, cy, r, -math.pi / 2, math.pi / 2)
        ctx.arc(cx - w / 2 + r, cy, r, math.pi / 2, 3 * math.pi / 2)
        ctx.close_path()
        ctx.set_source_rgb(*rgb(color))
        if stroke:
            ctx.set_line_width(stroke)
            ctx.stroke()
        else:
            ctx.fill()
    track(0, ink)
    track(.055, oval)
    track(.13, line, .022)
    track(.19, line, .022)
    track(.255, ink)
    track(.285, cloth)
    ctx.restore()


def bridge(ctx, color):
    """The piece between the legs sits higher on the front (see make_national_kits.py)."""
    ctx.set_source_rgb(*rgb(color))
    ctx.new_path()
    for x, y in [(-.16, .19), (-.10, .38), (-.06, .45), (.06, .45), (.10, .38), (.16, .19)]:
        ctx.line_to(x, y)
    ctx.fill()


def side_label(ctx, font, text, color, right, height=.105):
    """Along the thigh; on the right leg it reads from the hip down."""
    ctx.save()
    ctx.translate(0, .44)
    ctx.rotate(-math.pi / 2 if right else math.pi / 2)
    ctx.scale(.84, 1.19)
    lettering(ctx, font, text, 0, 0, height, color, .62, .05)
    ctx.restore()


BOTH = ('sleeve_L', 'sleeve_R')
LEGS = (('shorts_L', .25), ('shorts_R', .75))  # Outer side of each leg.


def retro():
    sheet = Sheet()
    blue, cream, gold, navy, black = '#17489b', '#f4ead2', '#f2a12c', '#111c44', '#1b1c20'

    def cloth(ctx):
        band(ctx, -.03, 1.03, blue)
        band(ctx, .485, .735, cream)
        band(ctx, .452, .474, gold)
        band(ctx, .746, .768, gold)
        band(ctx, .955, 1.03, cream)
        band(ctx, .940, .955, gold)
        band(ctx, -.03, WAIST, black)

    def back(ctx):
        wordmark(ctx, 0, .612, .138, navy, gold, navy, cream, .47)
        for side in (-1, 1):  # Two pockets with a button, as they were knitted in 1968.
            x = side * .085
            band(ctx, .375, .392, cream, x - .072, x + .072)
            ctx.set_source_rgb(*rgb('#0f3478'))
            ctx.set_line_width(.006)
            ctx.rectangle(x - .072, .2, .144, .175)
            ctx.stroke()
            ctx.save()
            ctx.translate(x, .345)
            ctx.scale(.011, .0095)
            ctx.arc(0, 0, 1, 0, 7)
            ctx.restore()
            ctx.set_source_rgb(*rgb(gold))
            ctx.fill()

    def front(ctx):
        wordmark(ctx, 0, .612, .138, navy, gold, navy, cream, .47)
        band(ctx, .77, .955, cream, -.006, .006)
        bridge(ctx, black)

    def arm(ctx):
        band(ctx, -.03, 1.03, blue)
        band(ctx, HEM - .03, HEM + .062, cream)
        band(ctx, HEM + .070, HEM + .086, gold)
        band(ctx, HEM + .094, HEM + .110, cream)

    def leg(ctx):
        band(ctx, -.03, 1.03, black)
        band(ctx, .012, .040, gold)
        band(ctx, .046, .074, cream)
    sheet.cell('torso', 0, cloth)
    sheet.cell('torso', 0, back)
    sheet.cell('torso', .5, front)
    for name in BOTH:
        sheet.cell(name, 0, arm)
    for name, outer in LEGS:
        sheet.cell(name, 0, leg)
        sheet.cell(name, outer, lambda ctx: side_label(ctx, BLOCK, 'VÉLODROME', cream, outer > .5, .115))
    sheet.save('retro_suit.png', 1536, .035)


def hairs(ctx, seed, count, density, color, length=(.016, .034)):
    """Short strokes, all leaning a little: the fur of a bee."""
    rng = np.random.default_rng(seed)
    ctx.set_source_rgb(*rgb(color))
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    for _ in range(count):
        x, y = rng.uniform(-.5, .5), rng.uniform(0, 1.02)
        if rng.random() > density(x, y):
            continue
        size, lean = rng.uniform(*length), rng.normal(0, .22)
        ctx.set_line_width(rng.uniform(.0030, .0052))
        ctx.move_to(x, y)
        ctx.line_to(x + size * lean, y - size)
        ctx.stroke()


def yellow():
    sheet = Sheet()
    sun, black = '#ffdc14', '#141518'

    def fur(x, y):  # Thick at the waist and along the ribs, bare on the shoulders.
        return min(1.0, max(0.0, 1.15 - (y - .18) / .40)) + .75 * max(0.0, 1 - abs(abs(x) - .25) / .07) * (y < .74)

    def cloth(ctx):
        band(ctx, -.03, 1.03, sun)
        hairs(ctx, 7, 9000, fur, black)
        band(ctx, .955, 1.03, black)
        band(ctx, -.03, WAIST, black)

    def names(ctx):
        lettering(ctx, BLOCK, 'WIELERPRAAT', 0, .775, .080, black, .36)
        lettering(ctx, SAIRA, 'EUROMAX', 0, .665, .062, black, .24)

    def arm(ctx):
        band(ctx, -.03, 1.03, sun)
        hairs(ctx, 8, 2600, lambda x, y: max(0.0, 1.0 - (y - .62) / .16), black, (.02, .045))
        stripes(ctx, HEM + .004, HEM + .064, ['#141518', '#ffd400', '#e5232e'])
        band(ctx, HEM - .03, HEM + .004, black)

    def leg(ctx):
        band(ctx, -.03, 1.03, black)
        band(ctx, .012, .034, sun)
    sheet.cell('torso', 0, cloth)
    sheet.cell('torso', 0, names)
    sheet.cell('torso', .5, names)
    sheet.cell('torso', .5, lambda ctx: bridge(ctx, black))
    for name in BOTH:
        sheet.cell(name, 0, arm)
    for name, outer in LEGS:
        sheet.cell(name, 0, leg)
        sheet.cell(name, outer, lambda ctx: side_label(ctx, BLOCK, 'WIELERPRAAT', sun, outer > .5))
    sheet.save('yellow_suit.png', 1024)


def facets(ctx, seed, count, colors):
    """Large slanted planes of slightly different blue."""
    rng = np.random.default_rng(seed)
    for _ in range(count):
        x, y, w, h = rng.uniform(-.5, .5), rng.uniform(.1, 1), rng.uniform(.05, .16), rng.uniform(.10, .30)
        ctx.set_source_rgba(*rgb(colors[rng.integers(len(colors))]), .5)
        ctx.new_path()
        ctx.move_to(x, y)
        ctx.line_to(x + w, y + h * .55)
        ctx.line_to(x + w * .8, y - h * .5)
        ctx.line_to(x - w * .3, y - h)
        ctx.fill()


def blue():
    sheet = Sheet()
    top, low, navy, white, red = '#2f7de0', '#143a94', '#0e1c44', '#f6f8fb', '#d61e2d'

    def fade(ctx, y0, y1):
        shade = cairo.LinearGradient(0, y0, 0, y1)
        shade.add_color_stop_rgb(0, *rgb(low))
        shade.add_color_stop_rgb(1, *rgb(top))
        ctx.set_source(shade)
        ctx.rectangle(-.5, -.03, 1.0, 1.06)
        ctx.fill()

    def cloth(ctx):
        fade(ctx, .22, .86)
        facets(ctx, 5, 46, ['#1b4fb4', '#3f8df0', '#123a92'])
        stripes(ctx, .915, .960, RAINBOW)
        band(ctx, .960, 1.03, low)
        band(ctx, -.03, WAIST, navy)

    def names(ctx):
        band(ctx, .628, .852, red, -.205, .205)  # The block of the logo.
        lettering(ctx, SAIRA, 'EUROMAX', 0, .740, .132, white, .36)
        lettering(ctx, BLOCK, 'CYCLING LIVE', 0, .582, .046, white, .28)

    def arm(ctx):
        fade(ctx, .50, 1.0)
        stripes(ctx, HEM + .006, HEM + .092, RAINBOW)
        band(ctx, HEM - .03, HEM + .006, navy)

    def leg(ctx):
        band(ctx, -.03, 1.03, navy)
        band(ctx, .012, .034, top)
    sheet.cell('torso', 0, cloth)
    sheet.cell('torso', 0, names)
    sheet.cell('torso', .5, names)
    sheet.cell('torso', .5, lambda ctx: bridge(ctx, navy))
    for name in BOTH:
        sheet.cell(name, 0, arm)
    for name, outer in LEGS:
        sheet.cell(name, 0, leg)
        sheet.cell(name, outer, lambda ctx: side_label(ctx, SAIRA, 'EUROMAX', white, outer > .5))
    sheet.save('blue_suit.png', 1024)


def rainbow():
    sheet = Sheet()
    white, black = '#fbfbf9', '#17181b'

    def cloth(ctx):
        band(ctx, -.03, 1.03, white)
        stripes(ctx, .395, .600, RAINBOW)

    def names(ctx):
        lettering(ctx, BLOCK, "TOUR D'AMBIANCE", 0, .765, .060, black, .38)
        lettering(ctx, SAIRA, 'VÉLODROME', 0, .675, .052, '#d81f2c', .24)

    def arm(ctx):
        band(ctx, -.03, 1.03, white)
        stripes(ctx, HEM + .006, HEM + .110, RAINBOW)

    def leg(ctx):
        band(ctx, -.03, 1.03, white)
        stripes(ctx, .015, .085, RAINBOW)
    sheet.cell('torso', 0, cloth)
    sheet.cell('torso', 0, names)
    sheet.cell('torso', .5, names)
    sheet.cell('torso', .5, lambda ctx: bridge(ctx, white))
    for name in BOTH:
        sheet.cell(name, 0, arm)
    for name, outer in LEGS:
        sheet.cell(name, 0, leg)
        sheet.cell(name, outer, lambda ctx: side_label(ctx, BLOCK, "TOUR D'AMBIANCE", black, outer > .5))
    sheet.save('rainbow_suit.png', 1024)


def cannibal():
    """Orange-brown with a black band, as the greatest wore it; no sponsor, just his first name."""
    sheet = Sheet()
    orange, black, white, short = '#d8742a', '#17181b', '#f6efe0', '#17181b'

    def cloth(ctx):
        band(ctx, -.03, 1.03, orange)
        band(ctx, .500, .690, black)
        band(ctx, .955, 1.03, black)
        band(ctx, -.03, WAIST, short)

    def back(ctx):
        lettering(ctx, BLOCK, 'EDDY', 0, .595, .118, white, .40)
        band(ctx, .255, .425, white, -.098, .098)  # The number of his first Tour.
        lettering(ctx, BLOCK, '51', 0, .340, .125, black, .15)

    def front(ctx):
        lettering(ctx, BLOCK, 'EDDY', 0, .595, .118, white, .40)
        band(ctx, .70, .955, black, -.005, .005)
        bridge(ctx, short)

    def arm(ctx):
        band(ctx, -.03, 1.03, orange)
        band(ctx, HEM - .03, HEM + .070, black)

    def leg(ctx): band(ctx, -.03, 1.03, short)
    sheet.cell('torso', 0, cloth)
    sheet.cell('torso', 0, back)
    sheet.cell('torso', .5, front)
    for name in BOTH: sheet.cell(name, 0, arm)
    for name, _outer in LEGS: sheet.cell(name, 0, leg)
    sheet.save('cannibal_suit.png', 1024, .030)


def helmet(name, paint, size=512):
    """paint(x, z, v, u) gets the spot on the shell: x to the viewer's right, z to the front, v up."""
    n = size * 2
    px = (np.arange(n) + .5) / n
    u = ((px - .02) / (.96 / 1.5))[None, :].repeat(n, 0)
    v = (1 - (px - .02) / .96)[:, None].repeat(n, 1)
    turn, polar = u * 2 * np.pi, (1 - v) * np.pi * .62
    x, z = -np.sin(polar) * np.sin(turn), -np.sin(polar) * np.cos(turn)
    image = np.clip(paint(x, z, v, u % 1.0) * 255, 0, 255).astype(np.uint8)
    Image.fromarray(image, 'RGB').resize((size, size), Image.LANCZOS).save(OUT / f'{name}_helmet.png')


def fill(shape, color):
    return np.broadcast_to(np.array(rgb(color), np.float32), shape + (3,)).copy()


def leather(x, z, v, u):
    """The hairnet of old: padded leather bars from front to back and a band around the head."""
    thread, low, high = np.array(rgb('#ecd4a4')), .30, .47
    bar = np.abs((x / .27 + .5) % 1.0 - .5) * 2  # 0 in the middle of a bar, 1 in the gap.
    image = fill(x.shape, '#a8642f') * (1.10 - .50 * np.clip(bar / .74, 0, 1) ** 3)[..., None]
    image[bar > .74] = rgb('#2a1a12')
    image[(np.abs(bar - .56) < .05) & ((z * 26) % 1.0 < .55)] = thread
    t = np.abs((v - low) / (high - low) * 2 - 1)
    hoop = t < 1
    image[hoop] = (fill(x.shape, '#8f4f22') * (1.12 - .5 * t ** 4)[..., None])[hoop]
    image[hoop & (np.abs(t - .66) < .07) & ((u * 70) % 1.0 < .55)] = thread
    image[v <= low] = np.array(rgb('#8f4f22')) * .8
    return image


def shell(base, centre):
    """One colour with stripes from front to back: (from x, to x, colour)."""
    def paint(x, _z, _v, _u):
        image = fill(x.shape, base)
        for x0, x1, color in centre:
            image[(x >= x0) & (x < x1)] = rgb(color)
        return image
    return paint


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    retro()
    yellow()
    blue()
    rainbow()
    cannibal()
    helmet('retro', leather)
    helmet('yellow', shell('#ffdc14', [(-.22, .22, '#141518')]))
    helmet('blue', shell('#f6f8fb', [(-.24, -.10, '#2f7de0'), (-.10, .10, '#143a94'), (.10, .24, '#2f7de0')]))
    helmet('rainbow', shell('#fbfbf9', [(-.20 + i * .08, -.12 + i * .08, c) for i, c in enumerate(RAINBOW)]))


if __name__ == '__main__':
    main()
