"""What stands and moves along the Amblève, computed point by point, no Blender needed: the cave with its
underground stream, the BMX riders who jump over the road, and the deer of the safari park.

python3 build_river.py [name ...]     (needs numpy and Pillow)

Uses the tools of build_ardennes.py. Metres, y up, front towards +z, +x is the left side. Meshes with a
name of their own (Neck, Leg, Wheel) have their hinge in the origin; see venues/ardennes.
"""
from pathlib import Path
import math, sys
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE)); sys.path.insert(0, str(HERE.parent / 'roubaix_tour'))
import build_landmarks as base
from build_ardennes import skin, ball, shade
from build_landmarks import Mesh, rgb, v, TAU, UP
base.OUT = HERE.parents[1] / 'ardennes'
rng = np.random.default_rng(1949)


# --- the cave ------------------------------------------------------------------------------------------------

FACE = -5.5  # The rock begins this far behind the middle of the river, where the origin is.
DEEP = -47.0


def bend(z):
    """Middle of the passage: the same line as the stream in ardennes_valleys.py."""
    return float(np.interp(-z, [0, 22, 27.5, 33, 39.5, 47], [0, 0, 2.1, 5, 8.3, 12.5]))


LAMPS = [(v(-4.2, 1.2, -8.5), (255, 170, 88), 30), (v(4.6, 1.0, -13.0), (255, 176, 92), 26), (v(-4.0, 3.9, -18.5), (74, 196, 214), 30), (v(4.1, 1.2, -24.0), (255, 150, 74), 24),
         (v(6.9, 2.6, -29.0), (90, 210, 190), 26), (v(1.6, 1.0, -35.0), (255, 168, 86), 20)]


def lit(p, n, stone, seed=0.0):
    """Colour of wet rock by the light of a few lamps. The game draws it as it is, without the sun."""
    glow = np.zeros(3)
    for at, tint, power in LAMPS:
        d = at - p; far = np.linalg.norm(d); glow += np.array(tint) / 255 * power / (4 + far ** 2) * max(.12, .30 + .70 * float(n @ d) / max(far, .01))
    day = max(0.0, 1 - (FACE - p[2]) / 9.0) ** 2 * .20  # Daylight does not come far.
    c = np.array(stone) / 255 * (glow * .30 + day * np.array([.85, .95, 1.0]) + .008)
    return tuple(int(255 * min(1, 1.5 * q / (1 + .9 * q)) ** (1 / 1.25)) for q in c * (1 + seed))  # Never quite white.


def cave():
    face, glow = Mesh(), Mesh()
    LAYERS, W = 26, 61
    noise = lambda n, m: np.interp(np.linspace(0, 1, m), np.linspace(0, 1, n), rng.normal(size=n))
    strata = np.array([noise(13, W) for _ in range(LAYERS)]); tone = rng.normal(size=LAYERS) * .09

    def rock(x, y):
        """Depth of the face at this spot, in layers that lean back."""
        i = int(np.clip(y / .72, 0, LAYERS - 1)); j = (x + 27) / 54 * (W - 1); k = int(np.clip(j, 0, W - 2))
        lump = strata[i][k] * (1 - (j - k)) + strata[i][k + 1] * (j - k)
        return FACE - max(0, y - 1) * .30 - .012 * max(0, abs(x) - 9) ** 1.7 + lump * .62 + (.36 if i % 3 == 0 else 0)

    def arch(t, grow=0.0):
        """Outline of the mouth: t from 0 (right foot) over the top to 1 (left foot)."""
        a = math.pi * t; wobble = .34 * math.sin(t * 23 + 1.3) + .22 * math.sin(t * 51)
        return (5.3 + grow + wobble * .7) * math.cos(a), -.9 + (8.7 + grow + wobble) * math.sin(a) ** .72

    SPOKES, RINGS = 46, 15
    def outer(t):
        a = math.pi * t; x, y = 27 * math.cos(a) / max(abs(math.cos(a)), abs(math.sin(a)) * .62), 27 * math.sin(a) / max(abs(math.cos(a)), abs(math.sin(a)) * .62)
        return float(np.clip(x, -27, 27)), float(min(max(y, -.9), 18.4 - .010 * np.clip(x, -27, 27) ** 2 + .9 * math.sin(x * .31) + .5 * math.sin(x * .83)))
    rows = []
    for r in range(RINGS + 1):
        u = (r / RINGS) ** 1.25; row = []
        for s in range(SPOKES + 1):
            t = s / SPOKES; (x0, y0), (x1, y1) = arch(t), outer(t)
            x, y = x0 + (x1 - x0) * u, y0 + (y1 - y0) * u
            row.append(v(x, y, rock(x, y) - .9 * (1 - u) ** 6))
        rows.append(row)
    stone, moss = rgb('#a39d90'), rgb('#56703c')
    def paint(i, j):
        p = rows[i][j]; layer = int(np.clip(p[1] / .72, 0, LAYERS - 1))
        green = math.sin(p[0] * .7 + p[1] * .3) + math.sin(p[0] * .23 + 2) + (p[1] - 13.5) * .5
        k = .96 + tone[layer] - (.15 if layer % 3 == 2 else 0) + rng.normal() * .022
        return shade(moss, k + .05) if green > 1.35 else shade(stone, k)
    for i in range(RINGS):  # Visible from both sides: where the rock folds over, no hole.
        for j in range(SPOKES):
            a, b, c, d = rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]; tint = paint(i, j)
            for three in ((a, b, c), (a, c, d)): face.triangle(*three, v(0, .2, 1), tint); face.triangle(*three, v(0, -.2, -1), tint)
    top = rows[-1]  # Grass on the edge, running back into the hill.
    for a, b in zip(top, top[1:]):
        if max(a[1], b[1]) > 4: face.quad(a, b, b + v(0, .5, -7), a + v(0, .5, -7), UP, moss)
    # Blocks at the foot, left and right of the water.
    for _ in range(40):
        side = rng.choice((-1, 1)); x = side * rng.uniform(5.6, 24); r = rng.uniform(.35, 1.35)
        ball(face, v(x, r * .2 - .2, FACE + rng.uniform(.2, 2.2)), (r, r * .72, r * .9), shade(stone, rng.uniform(.8, 1.1)), 7, 5)

    # The passage itself.
    brown, pale = rgb('#a08a70'), rgb('#d8c6a4')
    def ring(z, k):
        wide = float(np.interp(-z, [5.5, 9, 15, 21, 28, 36, 47], [1.0, 1.10, 1.32, 1.14, 1.28, 1.0, .72])); out = []
        for s in range(SPOKES + 1):
            t = s / SPOKES; x, y = arch(t); rough = 1 + .050 * math.sin(s * 1.9 + k * 1.3) + .045 * math.sin(s * .8 - k * 2.1)
            out.append(v(bend(z) + x * wide * rough, -.9 + (y + .9) * (wide * .55 + .45) * rough, z))
        return out
    zs = [FACE - .9 + .9] + list(np.arange(FACE - 1.4, DEEP, -1.5)) + [DEEP]
    tube = [[p.copy() for p in rows[0]]] + [ring(z, k) for k, z in enumerate(zs[1:])]
    for k in range(len(tube) - 1):
        for s in range(SPOKES):
            a, b, c, d = tube[k][s], tube[k][s + 1], tube[k + 1][s + 1], tube[k + 1][s]
            mid = (a + b + c + d) / 4; inward = v(bend(mid[2]), 2.2, mid[2]) - mid; inward /= np.linalg.norm(inward)
            flow = .5 + .5 * math.sin(s * 2.3 + math.sin(k * .9) * 2)
            glow.quad(a, b, c, d, inward, lit(mid, inward, tuple(int(p + (q - p) * flow) for p, q in zip(brown, pale)), rng.normal() * .05))
    end = tube[-1]
    for s in range(SPOKES): glow.triangle(end[s], end[s + 1], v(bend(DEEP), 1.5, DEEP), v(0, 0, 1), rgb('#050505'))
    # Ten thousand years of dripping.
    def cone(at, tall, r, down):
        sides = 7; tip = at - UP * tall if down else at + UP * tall
        for q in range(sides):
            a, b = TAU * q / sides, TAU * (q + 1) / sides; p0, p1 = at + v(math.cos(a), 0, math.sin(a)) * r, at + v(math.cos(b), 0, math.sin(b)) * r
            m0, m1 = at + (tip - at) * .45 + (p0 - at) * .42, at + (tip - at) * .45 + (p1 - at) * .42; n = v(math.cos((a + b) / 2), .1, math.sin((a + b) / 2))
            glow.quad(p0, p1, m1, m0, n, lit((p0 + m1) / 2, n, pale)); glow.triangle(m0, m1, tip, n, lit(tip, n, pale, .12))
    for _ in range(120):
        k = int(rng.integers(1, len(tube) - 5)); s = int(rng.integers(7, SPOKES - 6)); p = tube[k][s] + v(0, .25, rng.uniform(-.7, .7))
        if p[1] < 3.2: continue
        cone(p, rng.uniform(.5, 2.1) * (1.25 if 14 < s < 32 else .7), rng.uniform(.10, .24), True)
    for _ in range(46):
        z = rng.uniform(-38, FACE - 2.5); side = rng.choice((-1, 1)); half = float(np.interp(-z, [5.5, 9, 15, 21, 28, 36, 47], [1.0, 1.10, 1.32, 1.14, 1.28, 1.0, .72])) * 5.0
        cone(v(bend(z) + side * rng.uniform(3.7, max(3.8, half - .3)), -.35, z), rng.uniform(.5, 2.3), rng.uniform(.16, .36), False)
    for z, x in ((-16.5, 4.9), (-22.5, -4.4), (-30.0, 9.3)):  # Where two have met.
        for down in (0, 1): cone(v(bend(z) * 0 + x, 6.4 if down else -.6, z), 4.2, .46, bool(down))
    for at, tint, _ in LAMPS: ball(glow, at, .13, tuple(min(255, int(q * 1.2)) for q in tint), 8, 6)
    # Banks inside, just above the water.
    for side in (-1, 1):
        for k in range(1, len(tube) - 1):
            z0, z1 = tube[k][0][2], tube[k + 1][0][2]; q = lambda z, x: v(bend(z) + side * x, .10 if x < 3.6 else .34, z)
            for x0, x1 in ((2.9, 3.6), (3.6, 7.6)): glow.quad(q(z0, x0), q(z0, x1), q(z1, x1), q(z1, x0), UP, lit(q((z0 + z1) / 2, x0 + .6), UP, brown, rng.normal() * .06))
    base.write('cave.glb', dict(Paint=face, Glow=glow))


# --- BMX ---------------------------------------------------------------------------------------------------------

SUITS = [('#e8432e', '#f6f2e6', '#17181b'), ('#1f5fc4', '#f2c52e', '#f2f2ee'), ('#f2c52e', '#17181b', '#e8432e'), ('#2aa06a', '#f6f2e6', '#ec622a')]


def bmx():
    """A 20-inch bicycle and whoever stands on it: knees bent, chin over the bars. Origin on the ground between the wheels."""
    parts = {}
    black, steel, tan = rgb('#17181b'), rgb('#b9bfc2'), rgb('#c9a06a')
    wheel = Mesh()  # hinge: the axle
    for k in range(18):
        a, b = TAU * k / 18, TAU * (k + 1) / 18
        o = lambda q, r, x: v(x, math.cos(q) * r, math.sin(q) * r)
        for r0, r1, x0, x1, c in ((.262, .262, -.026, .026, black), (.262, .215, .026, .020, tan), (.262, .215, -.026, -.020, tan), (.215, .215, .020, -.020, steel)):
            wheel.quad(o(a, r0, x0), o(b, r0, x0), o(b, r1, x1), o(a, r1, x1), v(x0 + x1, math.cos(a), math.sin(a)) if r0 == r1 else v(x0, 0, 0), c)
    for k in range(9): a = TAU * k / 9; wheel.bar(v(.012 * (-1) ** k, 0, 0), v(0, math.cos(a) * .22, math.sin(a) * .22), .006, steel, 3)
    ball(wheel, v(0, 0, 0), (.05, .028, .028), black, 7, 4)
    parts['Wheel'] = wheel
    for i, (main, second, hat) in enumerate(SUITS):
        main, second, hat = rgb(main), rgb(second), rgb(hat)
        m = Mesh(); crank, seat, head0, head1, rear, front = v(0, .29, -.06), v(0, .56, -.23), v(0, .60, .30), v(0, .71, .27), v(0, .262, -.44), v(0, .262, .48)
        for a, b, w in ((crank, head0, .045), (seat, head1, .038), (crank, seat, .036), (head0 - (head1 - head0) * .3, head1, .050)): m.bar(a, b, w, main, 7)
        for s in (-1, 1):
            o = v(s * .055, 0, 0)
            m.bar(crank + o * .7, rear + o, .022, main, 5); m.bar(seat + o * .6, rear + o, .020, main, 5); m.bar(head0 + o + v(0, -.04, .015), front + o, .030, second, 6)
            m.bar(crank + v(s * .05, 0, 0), crank + v(s * .07, 0, s * .17), .022, steel, 5); m.bar(crank + v(s * .07, 0, s * .17), crank + v(s * .17, 0, s * .17), .045, black, 4)
            m.bar(v(0, .74, .29), v(s * .17, .78, .29), .024, steel, 5); m.bar(v(s * .17, .78, .29), v(s * .24, .97, .26), .024, steel, 5); m.bar(v(s * .24, .97, .26), v(s * .38, .98, .22), .034, black, 6)
        m.bar(v(s * .24, .90, .265), v(-.22, .90, .265), .020, steel, 5)
        m.bar(seat, seat + v(0, .06, -.02), .026, black, 5); skin(m, [(seat + v(0, .075, -.12), .055, .022), (seat + v(0, .08, 0), .040, .022), (seat + v(0, .075, .11), .014, .016)], black, 7, 2)
        m.quad(v(-.11, .98, .315), v(.11, .98, .315), v(.11, .78, .335), v(-.11, .78, .335), v(0, 0, 1), rgb('#f6f2e6')); m.quad(v(-.11, .98, .315), v(.11, .98, .315), v(.11, .78, .335), v(-.11, .78, .335), v(0, 0, -1), black)
        parts['Bike%d' % i] = m
        r = Mesh(); hip, chest, neck = v(0, .86, -.30), v(0, 1.14, -.02), v(0, 1.29, .12)
        skin(r, [(hip + v(0, -.06, -.10), .10, .08), (hip, .165, .145), (v(0, 1.00, -.17), .155, .125), (chest, .195, .140), (v(0, 1.24, .06), .165, .120), (neck, .070, .070)], lambda t, a: main if t > .34 else second, 12, 3)
        for s in (-1, 1):
            knee, ankle = v(s * .21, .66, .10 + .04 * s), v(s * .13, .40, -.10 + .17 * s)
            skin(r, [(hip + v(s * .09, -.02, 0), .095, .105), (knee, .070, .078), (ankle, .048, .052)], lambda t, a: second if t < .48 or t > .62 else black, 9, 3)
            skin(r, [(ankle + v(0, -.02, -.07), .035, .03), (ankle + v(0, -.045, .02), .045, .036), (ankle + v(0, -.060, .13), .036, .022)], black, 8, 2)
        o = v(0, 1.45, .20)  # A full-face helmet: peak, goggles, chin.
        ball(r, o, (.145, .155, .175), hat, 14, 9); skin(r, [(o + v(0, -.105, .02), .115, .050), (o + v(0, -.100, .13), .090, .050), (o + v(0, -.085, .21), .050, .038)], main, 10, 2)
        r.quad(o + v(-.105, .055, .135), o + v(.105, .055, .135), o + v(.095, -.045, .160), o + v(-.095, -.045, .160), v(0, 0, 1), rgb('#222a33')); r.bar(o + v(-.09, .0, .165), o + v(.09, .0, .165), .020, rgb('#8fd0e8'), 4)
        for side in (1, -1): r.quad(o + v(-.10, .095, .11), o + v(.10, .095, .11), o + v(.085, .130, .30), o + v(-.085, .130, .30), v(0, side, 0), second if side > 0 else black)
        r.quad(v(-.075, 1.20, -.135), v(.075, 1.20, -.135), v(.085, 1.03, -.255), v(-.085, 1.03, -.255), v(0, .6, -1), rgb('#f6f2e6'))  # His number.
        parts['Rider%d' % i] = r
        for name, hands in (('Arms', [v(.33, .99, .23), v(-.33, .99, .23)]), ('Wide', [v(.78, 1.44, .02), v(-.78, 1.44, .02)])):
            arm = Mesh()
            for s, hand in zip((1, -1), hands):
                shoulder = v(s * .17, 1.23, .05); elbow = (shoulder + hand) / 2 + (v(s * .15, .03, -.04) if name == 'Arms' else v(0, -.02, -.02))
                skin(arm, [(shoulder, .066, .066), (elbow, .048, .050), (hand, .034, .036)], lambda t, a: main if t < .86 else black, 8, 3); ball(arm, hand, (.046, .040, .046), black, 7, 5)
            parts['%s%d' % (name, i)] = arm
    base.write('bmx.glb', parts)


# --- deer --------------------------------------------------------------------------------------------------------------

NECK = v(0, .90, .40)  # hinge; the same numbers are in ardennes_safari.gd


def park_deer():
    """Red deer for the park: like the roe deer of build_ardennes.py, but the neck bends down to the grass."""
    coat, back, belly, white, dark = rgb('#a06a3e'), rgb('#7e4f2d'), rgb('#cfae86'), rgb('#f0e2c4'), rgb('#1b1613')
    def hide(t, a):
        up = math.sin(a * TAU)
        return white if t < .075 else back if up > .6 else coat if up > -.5 else belly
    body = Mesh()
    skin(body, [(v(0, .80, -.50), .04, .05), (v(0, .80, -.45), .135, .155), (v(0, .80, -.22), .155, .180), (v(0, .79, .06), .150, .180), (v(0, .81, .30), .140, .195), (v(0, .86, .42), .09, .13), (v(0, .88, .47), .03, .05)], hide)
    skin(body, [(v(0, .90, -.50), .028, .022), (v(0, .80, -.56), .020, .018), (v(0, .72, -.56), .006, .006)], back, 6, 2)
    def neck(stag):
        m = Mesh(); k = 1.35 if stag else 1.0; o = NECK
        skin(m, [(v(0, -.10, -.08), .075 * k, .13), (v(0, .06, .06), .070 * k, .110 * k), (v(0, .22, .16), .052 * k, .078 * k), (v(0, .33, .22), .052, .066)], lambda t, a: (shade(back, .85) if stag and t < .8 else coat) if math.sin(a * TAU) > -.5 else (shade(back, .8) if stag else belly), 12, 3)
        q = lambda x, y, z: v(x, y, z) - o + v(0, .005, 0)
        skin(m, [(q(0, 1.25, .58), .045, .05), (q(0, 1.26, .68), .068, .075), (q(0, 1.23, .78), .055, .055), (q(0, 1.195, .88), .034, .034), (q(0, 1.185, .915), .028, .026)], lambda t, a: dark if t > .93 else coat if math.sin(a * TAU) > -.3 else belly)
        for s in (-1, 1):
            ball(m, q(s * .058, 1.265, .735), .017, dark, 6, 4)
            for side, tint in ((1, belly), (-1, coat)): m.quad(q(s * .045, 1.30, .64), q(s * .10, 1.32, .63), q(s * .175, 1.44, .59), q(s * .095, 1.41, .60), v(0, .1, side), tint)
            if stag:  # Ten points.
                line = [q(s * .03, 1.32, .66), q(s * .11, 1.46, .58), q(s * .24, 1.66, .54), q(s * .27, 1.88, .60), q(s * .20, 2.04, .68)]
                for a, b, w in zip(line, line[1:], (.036, .032, .026, .018)): m.bar(a, b, w, rgb('#6b4f34'), 6)
                for a, b in ((line[1], v(s * .01, .03, .20)), (line[2], v(s * .10, .10, .14)), (line[3], v(s * .13, .13, .04)), (line[3], v(-s * .02, .16, .12))): m.bar(a, a + b, .018, rgb('#cdb890'), 5)
        return m
    leg = Mesh()
    skin(leg, [(v(0, .10, 0), .062, .105), (v(0, -.10, .015), .044, .064), (v(0, -.30, -.015), .024, .028), (v(0, -.52, .005), .018, .020), (v(0, -.68, .0), .017, .019), (v(0, -.735, .01), .024, .030)], lambda t, a: coat if t < .85 else rgb('#241c17'), 8, 2)
    base.write('park_deer.glb', dict(Body=body, Neck=neck(False), Stag=neck(True), Leg=leg))


ALL = dict(cave=cave, bmx=bmx, park_deer=park_deer)
if __name__ == '__main__':
    for name in sys.argv[1:] or ALL: ALL[name]()
