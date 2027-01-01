"""Artwork of the old city of Ghent: ashlar that takes the colour of the wall it is on,
the suit of the gentleman with the painting, and the painting itself.

The Just Judges is a panel of the altarpiece by the brothers Van Eyck (1432), stolen in the night of
10 April 1934 and never found. This one is drawn again from scratch: nobody knows where the real one is.

python3 make_gent_centre.py      (needs cairocffi, numpy, Pillow and fonttools)
"""
from pathlib import Path
import math
import sys
import cairocffi as cairo
import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / 'flanders'
sys.path.insert(0, str(HERE.parent / 'roubaix_tour'))


def stone():
    """4 x 4 m, courses of 50 cm. Nearly white: the builder brings the colour."""
    rng = np.random.default_rng(1180)
    size = 512
    art = np.zeros((size, size))
    course = size // 8
    for row in range(8):
        x = int(rng.integers(0, 70))
        first = x
        while x < size + first:
            wide = int(rng.integers(70, 130))
            if size + first - x - wide < 50:
                wide = size + first - x
            tone = rng.uniform(.76, .97)
            for k in range(wide):
                art[row * course:(row + 1) * course, (x + k) % size] = tone if 2 < k else .62
            x += wide
        art[row * course:row * course + 3] = .62
    grain = np.asarray(Image.fromarray((rng.random((size, size)) * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(1.1))) / 255 - .5
    art = np.clip(art + grain * .34, 0, 1)
    rgb = np.stack([art, art * .985, art * .955], -1)
    Image.fromarray((rgb * 255).astype('uint8')).save(OUT / 'gent_stone.png', optimize=True)


def rgb(value):
    return [int(value[i:i + 2], 16) / 255 for i in (1, 3, 5)]


def judges():
    """149 x 51 cm, with a gilt frame."""
    wide, tall = 352, 1024
    surface = cairo.ImageSurface(cairo.FORMAT_RGB24, wide, tall)
    ctx = cairo.Context(surface)
    rng = np.random.default_rng(1432)

    def paint(color, alpha=1.0):
        ctx.set_source_rgba(*rgb(color), alpha)
        ctx.fill()

    def blob(points, color, line='#1a1410', width=2.0):
        ctx.move_to(*points[0])
        for i in range(len(points)):  # Rounded through the middles.
            a, b = points[i], points[(i + 1) % len(points)]
            m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
            if i == 0:
                ctx.move_to(*m)
                continue
            p = points[i]
            ctx.curve_to(p[0], p[1], p[0], p[1], *m)
        a, b = points[0], points[1]
        ctx.curve_to(a[0], a[1], a[0], a[1], (a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        ctx.close_path()
        ctx.set_source_rgb(*rgb(color))
        ctx.fill_preserve()
        ctx.set_source_rgba(*rgb(line), .8)
        ctx.set_line_width(width)
        ctx.stroke()

    def oval(x, y, a, b, color, turn=0.0):
        ctx.save()
        ctx.translate(x, y)
        ctx.rotate(turn)
        ctx.scale(a, b)
        ctx.arc(0, 0, 1, 0, 7)
        ctx.restore()
        paint(color)

    sky = cairo.LinearGradient(0, 0, 0, 430)
    for stop, color in ((0, '#3f74ab'), (.6, '#9dc0d6'), (1, '#e9e6cf')):
        sky.add_color_stop_rgb(stop, *rgb(color))
    ctx.set_source(sky)
    ctx.paint()
    for x, y, a in ((90, 90, 46), (150, 105, 38), (262, 66, 30)):
        oval(x, y, a, 11, '#e6edf0')
    # A castle on the hill, and the rocks beside the road.
    blob([(150, 420), (190, 330), (260, 300), (352, 280), (352, 440)], '#7f9a68')
    for x, w, h in ((214, 20, 70), (238, 34, 48), (274, 18, 92), (296, 26, 56)):
        ctx.rectangle(x, 300 - h, w, h + 10)
        paint('#c9c2ae')
        ctx.move_to(x - 3, 300 - h)
        ctx.line_to(x + w / 2, 300 - h - 26)
        ctx.line_to(x + w + 3, 300 - h)
        paint('#5d6b86')
    blob([(0, 190), (52, 168), (96, 214), (128, 262), (170, 330), (182, 430), (0, 470)], '#a8987a')
    blob([(0, 260), (44, 236), (84, 300), (120, 400), (110, 470), (0, 480)], '#8d7c60')
    for _ in range(150):  # Trees and bushes on top of them.
        x, y = rng.uniform(0, 130), rng.uniform(128, 232)
        oval(x, y + x * .35, rng.uniform(7, 16), rng.uniform(6, 12), ['#2d4a2a', '#3b5d31', '#537540'][rng.integers(3)])
    for _ in range(60):
        oval(rng.uniform(318, 352), rng.uniform(150, 300), rng.uniform(7, 14), rng.uniform(7, 12), ['#31502c', '#47693a'][rng.integers(2)])
    ctx.rectangle(0, 440, wide, 600)
    paint('#7c8a55')
    blob([(0, 800), (160, 770), (352, 800), (380, 1040), (-20, 1040)], '#b39b72')

    def rider(x, y, size, robe, hat, shape, skin='#dcae8a'):
        """Head and shoulders, looking to the right."""
        def at(u, v):
            return x + u * size, y + v * size
        blob([at(-.95, 2.5), at(-.80, 1.0), at(-.30, .62), at(.35, .66), at(.78, 1.2), at(.95, 2.5)], robe)
        for fold in (-.45, -.05, .38):
            ctx.move_to(*at(fold, .95))
            ctx.line_to(*at(fold * 1.5, 2.4))
            ctx.set_source_rgba(0, 0, 0, .25)
            ctx.set_line_width(size * .07)
            ctx.stroke()
        blob([at(-.34, .1), at(-.30, -.45), at(.16, -.55), at(.42, -.2), at(.50, .08), at(.38, .48), at(.02, .68), at(-.28, .45)], skin, width=1.4)
        oval(*at(.22, -.10), size * .05, size * .05, '#1c1512')
        ctx.move_to(*at(.16, .34))
        ctx.line_to(*at(.38, .30))
        ctx.set_source_rgb(*rgb('#8a3f30'))
        ctx.set_line_width(size * .06)
        ctx.stroke()
        if shape == 'fur':
            blob([at(-.62, -.28), at(-.50, -.72), at(.02, -.86), at(.52, -.62), at(.58, -.26), at(0, -.36)], '#6b4a2c')
            blob([at(-.42, -.62), at(-.30, -1.12), at(.10, -1.25), at(.40, -1.02), at(.42, -.62)], hat)
        elif shape == 'chaperon':
            blob([at(-.66, -.20), at(-.60, -.72), at(-.10, -.98), at(.50, -.74), at(.54, -.34), at(0, -.44)], hat)
            blob([at(-.62, -.4), at(-.92, .3), at(-.72, 1.1), at(-.44, .9), at(-.40, 0)], hat)
        else:
            blob([at(-.75, -.34), at(-.10, -.62), at(.78, -.36), at(.10, -.26)], hat)
            blob([at(-.36, -.46), at(-.24, -1.06), at(.22, -1.10), at(.36, -.48)], hat)

    def horse(x, y, size, coat, trim):
        def at(u, v):
            return x + u * size, y + v * size
        dark = '#%02x%02x%02x' % tuple(int(c * 190) for c in rgb(coat))
        for u, far in ((-1.15, 1), (.52, 1), (-1.42, 0), (.78, 0)):
            blob([at(u - .15, .5), at(u + .17, .5), at(u + .12, 1.35), at(u + .10, 2.0), at(u - .12, 2.0), at(u - .08, 1.3)], dark if far else coat)
            oval(*at(u, 2.03), size * .16, size * .09, '#2a211b')
        blob([at(-1.72, .1), at(-1.45, -.55), at(-.4, -.50), at(.6, -.55), at(1.10, -.10), at(.95, .72), at(-.2, .84), at(-1.45, .78)], coat)
        blob([at(.48, .15), at(.62, -.75), at(1.08, -1.50), at(1.42, -1.62), at(1.48, -1.30), at(1.90, -.72), at(1.86, -.46), at(1.58, -.44), at(1.32, -.78), at(1.16, .18)], coat)
        blob([at(.60, -.52), at(.98, -1.42), at(1.20, -1.62), at(1.02, -1.0), at(.78, -.3)], dark)
        oval(*at(1.50, -1.02), size * .06, size * .06, '#14100d')
        ctx.set_source_rgb(*rgb(trim))
        ctx.set_line_width(size * .09)
        for line in (((1.36, -1.34), (1.44, -.76), (1.86, -.60)), ((.62, -.30), (.88, .20), (1.05, .30)), ((-1.62, -.1), (-1.1, .2), (-.6, .05))):
            ctx.move_to(*at(*line[0]))
            for p in line[1:]:
                ctx.line_to(*at(*p))
            ctx.stroke()
        for k in range(7):
            oval(*at(.66 + k * .065, -.22 + k * .08), size * .055, size * .055, '#f0cf63')

    # Ten gentlemen; the ones behind first.
    for args in ((226, 398, 30, '#4a3c5c', '#243a2c', 'brim'), (284, 404, 31, '#6e2a22', '#20242c', 'chaperon'), (164, 420, 31, '#38523c', '#7a2d22', 'chaperon'),
                 (322, 438, 33, '#26364f', '#4f3a24', 'fur')):
        rider(*args)
    horse(262, 690, 74, '#7a4b2c', '#c7332a')
    rider(256, 500, 46, '#9c2a20', '#2a2430', 'chaperon')
    rider(118, 470, 40, '#1f2127', '#1a1a1e', 'chaperon')
    horse(96, 720, 76, '#4e3524', '#d8a93a')
    rider(180, 548, 47, '#2f5a46', '#8a2c22', 'brim')
    horse(150, 826, 92, '#e9e4d8', '#b3261f')
    rider(104, 616, 62, '#27498f', '#3a2c55', 'fur')
    # The long blue robe lies over the back of the white horse.
    blob([(44, 730), (78, 690), (146, 700), (176, 772), (150, 856), (66, 862)], '#27498f')
    for k in range(4):
        ctx.move_to(70 + k * 25, 720)
        ctx.line_to(62 + k * 29, 850)
    ctx.set_source_rgba(0, 0, 0, .28)
    ctx.set_line_width(5)
    ctx.stroke()
    blob([(54, 842), (160, 838), (164, 862), (56, 868)], '#6b4a2c')
    for _ in range(90):
        oval(rng.uniform(0, 352), rng.uniform(980, 1020), rng.uniform(3, 8), rng.uniform(2, 4), ['#8f7a55', '#c9b58c', '#55683a'][rng.integers(3)])
    frame(ctx, wide, tall)
    save(surface, wide, tall, 'gent_judges.png')


def frame(ctx, wide, tall):
    """Gilt, lighter on top."""
    for inset, color in ((0, '#5a3d12'), (4, '#d9a93c'), (11, '#f4d57a'), (15, '#a87722'), (22, '#3a270d')):
        ctx.set_source_rgb(*rgb(color))
        ctx.set_line_width(9)
        ctx.rectangle(inset + 2, inset + 2, wide - 2 * inset - 4, tall - 2 * inset - 4)
        ctx.stroke()


def save(surface, wide, tall, name):
    data = np.frombuffer(surface.get_data(), np.uint8).reshape(tall, wide, 4)[:, :, 2::-1]
    Image.fromarray(data.copy()).save(OUT / name, optimize=True)


def baptist():
    """The other panel that was stolen that night: Saint John, painted as if he were of stone. This one came back."""
    wide, tall = 352, 1024
    surface = cairo.ImageSurface(cairo.FORMAT_RGB24, wide, tall)
    ctx = cairo.Context(surface)

    def shape(points, color, line=True):
        m = lambda a, b: ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        ctx.move_to(*m(points[-1], points[0]))
        for i, p in enumerate(points):
            q = m(p, points[(i + 1) % len(points)])
            ctx.curve_to(p[0], p[1], p[0], p[1], *q)
        ctx.close_path()
        ctx.set_source_rgb(*rgb(color))
        ctx.fill_preserve()
        ctx.set_source_rgba(.14, .13, .12, .75 if line else 0)
        ctx.set_line_width(2.2)
        ctx.stroke()

    ctx.set_source_rgb(*rgb('#3b3833'))
    ctx.paint()
    niche = cairo.LinearGradient(40, 0, 312, 0)
    for stop, color in ((0, '#171512'), (.5, '#39352f'), (1, '#6b655a')):
        niche.add_color_stop_rgb(stop, *rgb(color))
    ctx.move_to(44, 860)
    ctx.line_to(44, 250)
    ctx.curve_to(44, 120, 130, 70, 176, 50)
    ctx.curve_to(222, 70, 308, 120, 308, 250)
    ctx.line_to(308, 860)
    ctx.close_path()
    ctx.set_source(niche)
    ctx.fill_preserve()
    ctx.set_source_rgb(*rgb('#8f887b'))
    ctx.set_line_width(12)
    ctx.stroke()
    light, stone_, dark = '#cfc8b8', '#a8a192', '#7b7568'
    shape([(60, 850), (292, 850), (300, 980), (52, 980)], stone_)  # Pedestal.
    shape([(120, 842), (160, 820), (170, 856), (112, 862)], light)
    shape([(190, 824), (236, 838), (246, 862), (184, 858)], light)
    shape([(112, 300), (150, 268), (206, 268), (246, 306), (262, 470), (250, 660), (262, 836), (170, 812), (98, 838), (108, 640), (92, 460)], stone_)
    for x0, x1 in ((134, 118), (168, 160), (206, 214), (232, 244)):  # Folds.
        ctx.move_to(x0, 420)
        ctx.curve_to(x0 + 10, 560, x1 - 12, 680, x1, 818)
        ctx.set_source_rgba(.20, .19, .17, .7)
        ctx.set_line_width(7)
        ctx.stroke()
        ctx.move_to(x0 + 9, 430)
        ctx.curve_to(x0 + 19, 560, x1 - 3, 680, x1 + 9, 812)
        ctx.set_source_rgba(.90, .88, .82, .6)
        ctx.set_line_width(4)
        ctx.stroke()
    shape([(92, 330), (128, 320), (150, 440), (210, 470), (200, 506), (120, 490), (88, 430)], light)  # He carries a lamb ...
    shape([(150, 418), (196, 396), (246, 408), (256, 452), (214, 480), (158, 470)], '#e4dfd2')
    shape([(232, 372), (262, 366), (280, 392), (262, 412), (238, 410)], '#e4dfd2')
    shape([(240, 374), (224, 384), (222, 400), (236, 394)], dark)
    ctx.arc(260, 386, 3.2, 0, 7)
    ctx.set_source_rgb(*rgb('#2b2823'))
    ctx.fill()
    for x in (172, 190, 222, 236):
        shape([(x, 462), (x + 9, 462), (x + 8, 498), (x + 1, 498)], '#d6d0c1')
    shape([(252, 310), (238, 326), (214, 372), (196, 404), (208, 418), (252, 392), (264, 336)], light)  # ... and points at it.
    shape([(140, 176), (160, 142), (196, 142), (214, 178), (210, 226), (178, 250), (146, 226)], light)
    shape([(138, 226), (134, 170), (150, 132), (202, 130), (220, 170), (216, 232), (206, 192), (196, 166), (158, 166), (148, 194)], dark)  # Hair and beard.
    shape([(148, 212), (176, 222), (206, 212), (202, 262), (178, 292), (154, 262)], dark)
    for x in (163, 190):
        ctx.arc(x, 190, 4, 0, 7)
        ctx.set_source_rgb(*rgb('#2b2823'))
        ctx.fill()
    from build_kits import BLOCK
    ctx.save()
    ctx.translate(90, 928)
    ctx.scale(17.6, -17.6)
    ctx.set_source_rgb(*rgb('#3a352d'))
    BLOCK.path(ctx, 'JOHANNES', .1)
    ctx.restore()
    ctx.fill()
    frame(ctx, wide, tall)
    save(surface, wide, tall, 'gent_baptist.png')


def suit():
    """A Sunday suit of 1934: a stockbroker does not ride in wool."""
    from build_kits import Sheet, band, BOTH, LEGS, bridge
    import build_kits
    build_kits.OUT = OUT
    build_kits.HEM = 0.0  # Long sleeves.
    sheet = Sheet()
    cloth_color, line, white, tie, dark = '#33363f', '#565b69', '#f1eee4', '#7d1f26', '#1f2127'

    def pinstripes(ctx):
        band(ctx, -.03, 1.03, cloth_color)
        for i in range(-14, 15):
            band(ctx, -.03, 1.03, line, i * .034 - .0012, i * .034 + .0012)

    def back(ctx):
        band(ctx, .955, 1.03, white)
        band(ctx, .20, .62, dark, -.002, .002)

    def front(ctx):
        ctx.move_to(-.115, 1.03)
        ctx.line_to(.115, 1.03)
        ctx.line_to(0, .50)
        ctx.set_source_rgb(*rgb(white))
        ctx.fill()
        ctx.move_to(-.022, .955)
        for p in ((.022, .955), (.034, .62), (0, .54), (-.034, .62)):
            ctx.line_to(*p)
        ctx.set_source_rgb(*rgb(tie))
        ctx.fill()
        for side in (-1, 1):  # Lapels.
            ctx.move_to(side * .115, 1.0)
            for p in ((side * .175, .80), (side * .130, .77), (side * .140, .73), (0, .49)):
                ctx.line_to(*p)
            ctx.set_source_rgb(*rgb(dark))
            ctx.fill()
        for y in (.44, .33):
            band(ctx, y, y + .016, '#0f1013', -.012, .012)
        band(ctx, .70, .735, white, .165, .215)  # Handkerchief.

    def arm(ctx):
        pinstripes(ctx)
        band(ctx, -.03, .035, white)
    sheet.cell('torso', 0, pinstripes)
    sheet.cell('torso', 0, back)
    sheet.cell('torso', .5, front)
    for name in BOTH:
        sheet.cell(name, 0, arm)
    for name, _outer in LEGS:
        sheet.cell(name, 0, pinstripes)
    sheet.save('gent_suit.png', 1024)


if __name__ == '__main__':
    stone()
    judges()
    baptist()
    suit()
