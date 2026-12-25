"""Everything around Villers Pratte that is computed point by point, no Blender needed: wild boar,
roe deer, giraffe, snowman, the revellers of the carnival, the racing car of the old circuit,
the rocks of the waterfall, the abbey, the chalet of the GO and the Vélodrome from outside.

python3 build_ardennes.py [name ...]     (needs numpy and Pillow)

Uses the mesh tools of ../roubaix_tour/build_landmarks.py. Metres, y up, front towards +z,
+x is the left side. Meshes with a name of their own (Leg, Neck, Wheel, Tail) have their
hinge in the origin; the game puts them in place, see venues/ardennes.
"""
from pathlib import Path
import math, sys
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'roubaix_tour'))
import build_landmarks as base
from build_landmarks import Mesh, rgb, v, TAU, UP
from PIL import Image
base.OUT = HERE.parents[1] / 'ardennes'
rng = np.random.default_rng(1892)


def shade(color, k): return tuple(int(max(0, min(255, c * k))) for c in color)


def skin(mesh, spine, color, sides=14, fine=4, cap=True):
    """Smooth body along a spine of (point, half width, half height); color may be a function of (t along, angle)."""
    P = np.array([p for p, *_ in spine], float); W = np.array([[a, b] for _, a, b in spine], float)
    t = np.linspace(0, 1, len(P)); T = np.linspace(0, 1, (len(P) - 1) * fine + 1)
    def spline(values):
        m = np.gradient(values, t, axis=0); out = []
        for q in T:
            i = min(int(q * (len(P) - 1)), len(P) - 2); h = t[i + 1] - t[i]; u = (q - t[i]) / h
            out.append((2*u**3 - 3*u**2 + 1) * values[i] + (u**3 - 2*u**2 + u) * h * m[i] + (-2*u**3 + 3*u**2) * values[i + 1] + (u**3 - u**2) * h * m[i + 1])
        return np.array(out)
    path, size = spline(P), np.maximum(spline(W), .002)
    along = np.gradient(path, axis=0); along /= np.maximum(np.linalg.norm(along, axis=1, keepdims=True), 1e-9)
    rows = []
    for p, d, (a, b) in zip(path, along, size):
        x = np.cross(UP if abs(d[1]) < .97 else v(0, 0, 1), d); x /= np.linalg.norm(x); y = np.cross(d, x)
        rows.append([p + x * a * math.cos(TAU * k / sides) + y * b * math.sin(TAU * k / sides) for k in range(sides + 1)])
    middle = lambda c: c - path[np.argmin(((path - c) ** 2).sum(1))]
    paint = (lambda i, j: color((i + .5) / (len(rows) - 1), (j + .5) / sides)) if callable(color) else color
    mesh.grid(rows, paint, middle)
    if cap:
        for row, p, d, s in ((rows[0], path[0], along[0], -1), (rows[-1], path[-1], along[-1], 1)):
            for a, b in zip(row, row[1:]): mesh.triangle(p, a, b, d * s, paint(0 if s < 0 else len(rows) - 2, 0) if callable(paint) else paint)


def ball(mesh, centre, r, color, sides=10, rows=6):
    r = v(r, r, r) if np.isscalar(r) else v(*r)
    grid = [[v(*centre) + r * v(math.sin(math.pi * i / rows) * math.cos(TAU * j / sides), math.cos(math.pi * i / rows), math.sin(math.pi * i / rows) * math.sin(TAU * j / sides)) for j in range(sides + 1)] for i in range(rows + 1)]
    mesh.grid(grid, color, lambda p: p - v(*centre))


# --- animals -------------------------------------------------------------------------------------------------

def boar(name='boar.glb', piglet=False):
    """Shoulder height .85 m; a piglet has stripes and is a good third of it."""
    k = .40 if piglet else 1.0
    dark, mid, light = rgb('#2d2622'), rgb('#4a3d33'), rgb('#7a6a58')
    if piglet: dark, mid, light = rgb('#5d4230'), rgb('#7d5a3e'), rgb('#d9bd8e')
    def coat(t, a):
        up = math.sin(a * TAU)
        if piglet: return light if .10 < t < .72 and int((up + 1) * 5.2) % 2 == 1 and up > -.3 else (mid if up > -.4 else shade(light, .9))
        n = .92 + .16 * ((math.sin(t * 91 + a * 37) + math.sin(t * 43 - a * 71)) * .5)
        return shade(dark if up > .55 else mid if up > -.35 else light, n)
    P = lambda x, y, z: v(x, y, z) * k
    m = Mesh()
    fat = .88 if piglet else 1.0
    skin(m, [(P(0, .60, -.66), .05 * k, .06 * k), (P(0, .60, -.60), .17 * k, .20 * k), (P(0, .61, -.34), .215 * k * fat, .255 * k * fat), (P(0, .62, 0), .23 * k * fat, .285 * k * fat), (P(0, .66, .32), .225 * k * fat, .315 * k * fat),
             (P(0, .66, .58), .17 * k, .24 * k), (P(0, .59, .80), .125 * k, .165 * k), (P(0, .49, .98), .085 * k, .105 * k), (P(0, .42, 1.13), .058 * k, .064 * k), (P(0, .41, 1.17), .05 * k, .054 * k)], coat)
    ball(m, P(0, .405, 1.18), (.055 * k, .048 * k, .02 * k), rgb('#8a6a5e'))
    if not piglet:  # bristles over the back, tusks
        for i in range(17):
            z = .66 - i * .066; y = float(np.interp(z, (-.6, -.34, 0, .32, .58, .70), (.80, .862, .902, .972, .895, .82)))
            for s in (-1, 1): m.triangle(P(s * .035, y - .035, z + .06), P(s * .035, y - .035, z - .07), P(0, y + .045 + .012 * (i % 3), z - .10), v(s, .3, 0), dark)
        for s in (-1, 1): m.bar(P(s * .07, .43, 1.02), P(s * .105, .53, 1.05), .022, rgb('#efe6cf'))
    for s in (-1, 1):
        a, b, c = P(s * .07, .76, .70), P(s * .16, .72, .72), P(s * .15, .93, .66)
        m.triangle(a, b, c, v(0, 0, 1), mid); m.triangle(a, b, c, v(0, 0, -1), dark)
        ball(m, P(s * .098, .60, .885), .019 * k * (1.5 if piglet else 1), rgb('#0d0c0b'), 6, 4)
    skin(m, [(P(0, .66, -.66), .014 * k, .014 * k), (P(.03, .56, -.74), .012 * k, .012 * k), (P(.05, .42, -.75), .010 * k, .010 * k), (P(.05, .34, -.74), .028 * k, .030 * k)], dark, 6, 2)
    leg = Mesh()
    skin(leg, [(P(0, .10, 0), .085 * k, .12 * k), (P(0, -.10, .01), .07 * k, .085 * k), (P(0, -.30, -.01), .043 * k, .045 * k), (P(0, -.50, 0), .034 * k, .036 * k), (P(0, -.545, .01), .042 * k, .050 * k)], lambda t, a: mid if t < .55 else dark, 9, 2)
    base.write(name, dict(Paint=m, Leg=leg))


def deer():
    """Roe deer, 1.15 m to the ears, with the white rump you see last."""
    m = Mesh(); coat, back, belly, white = rgb('#9a6a42'), rgb('#7c5232'), rgb('#cfae86'), rgb('#f4eee0')
    def hide(t, a):
        up = math.sin(a * TAU)
        if t < .075: return white
        return back if up > .6 else coat if up > -.5 else belly
    skin(m, [(v(0, .80, -.50), .04, .05), (v(0, .80, -.45), .13, .15), (v(0, .80, -.22), .15, .175), (v(0, .79, .06), .14, .17), (v(0, .80, .30), .13, .19), (v(0, .86, .44), .085, .14), (v(0, 1.02, .55), .056, .085), (v(0, 1.17, .62), .050, .068), (v(0, 1.235, .67), .055, .06)], hide)
    skin(m, [(v(0, 1.25, .60), .045, .05), (v(0, 1.26, .68), .068, .075), (v(0, 1.23, .78), .055, .055), (v(0, 1.195, .88), .034, .034), (v(0, 1.185, .915), .028, .026)], lambda t, a: rgb('#1b1613') if t > .93 else coat if math.sin(a * TAU) > -.3 else belly)
    for s in (-1, 1):
        ball(m, v(s * .058, 1.265, .735), .017, rgb('#0d0c0b'), 6, 4)
        for side, tint in ((1, belly), (-1, coat)): m.quad(v(s * .045, 1.30, .64), v(s * .10, 1.32, .63), v(s * .155, 1.46, .59), v(s * .085, 1.42, .60), v(0, .1, side), tint)
        m.bar(v(s * .028, 1.32, .69), v(s * .05, 1.50, .66), .020, rgb('#4a3a2c')); m.bar(v(s * .05, 1.50, .66), v(s * .035, 1.60, .70), .013, rgb('#b9a788')); m.bar(v(s * .045, 1.45, .665), v(s * .06, 1.51, .75), .012, rgb('#b9a788'))
    leg = Mesh()
    skin(leg, [(v(0, .10, 0), .060, .10), (v(0, -.10, .015), .042, .062), (v(0, -.30, -.015), .022, .026), (v(0, -.52, .005), .017, .019), (v(0, -.68, .0), .016, .018), (v(0, -.725, .01), .022, .028)], lambda t, a: coat if t < .85 else rgb('#241c17'), 8, 2)
    base.write('deer.glb', dict(Paint=m, Leg=leg))


def giraffe():
    """From the zoo next door (there really is one at the foot of La Redoute): 4.8 m of curiosity."""
    cream, patch, horn = rgb('#ead3a2'), rgb('#a5622c'), rgb('#4a3222')
    seeds = rng.random((420, 2)) * [1, 1]
    def coat(scale_t, scale_a):
        s = seeds * [scale_t, scale_a]
        def f(t, a):
            q = np.array([t * scale_t, a * scale_a]); d = np.abs(s - q); d[:, 1] = np.minimum(d[:, 1], scale_a - d[:, 1])
            d = np.sort(np.hypot(d[:, 0], d[:, 1]))
            return patch if d[1] - d[0] > .055 else cream
        return f
    m = Mesh()
    skin(m, [(v(0, 2.35, -.98), .10, .14), (v(0, 2.38, -.88), .33, .40), (v(0, 2.46, -.45), .42, .50), (v(0, 2.56, .05), .44, .56), (v(0, 2.70, .50), .39, .62), (v(0, 2.88, .82), .26, .44), (v(0, 3.02, .98), .19, .30)], coat(6.4, 7.2), 26, 9)
    for x, z in ((.24, .62), (-.24, .62), (.25, -.72), (-.25, -.72)):
        skin(m, [(v(x, 2.42, z), .14, .20), (v(x, 1.95, z), .115, .14), (v(x, 1.25, z + (.03 if z > 0 else -.04)), .075, .085), (v(x, .60, z), .052, .056), (v(x, .12, z), .058, .066), (v(x, 0, z + .02), .085, .10)], lambda t, a: horn if t > .93 else cream if t > .62 or (math.sin(t * 40) + math.sin(a * TAU * 2 + t * 23)) < -.2 else patch, 10, 5)
    skin(m, [(v(0, 2.45, -1.0), .03, .03), (v(0, 1.95, -1.10), .022, .022), (v(0, 1.45, -1.10), .05, .05), (v(0, 1.25, -1.09), .015, .015)], lambda t, a: horn if t > .66 else cream, 7, 3)
    n = Mesh()  # hinge at the shoulders: (0, 2.95, .85)
    skin(n, [(v(0, -.18, -.06), .24, .36), (v(0, .30, .20), .185, .25), (v(0, .95, .46), .15, .185), (v(0, 1.55, .66), .13, .16), (v(0, 1.78, .76), .12, .14)], coat(4.2, 4.0), 20, 11)
    skin(n, [(v(0, 1.80, .60), .10, .11), (v(0, 1.86, .76), .145, .15), (v(0, 1.80, 1.00), .115, .115), (v(0, 1.70, 1.22), .085, .085), (v(0, 1.66, 1.34), .078, .070), (v(0, 1.655, 1.38), .06, .05)], lambda t, a: shade(cream, .86) if t > .72 else (patch if (math.sin(t * 31) * math.sin(a * TAU * 3)) > .35 else cream), 14, 4)
    for s in (-1, 1):
        ball(n, v(s * .135, 1.90, .86), (.035, .04, .045), rgb('#120d0a'), 8, 5); ball(n, v(s * .158, 1.915, .875), .010, rgb('#ffffff'), 5, 3)
        n.bar(v(s * .055, 1.96, .70), v(s * .07, 2.17, .66), .05, cream, 6); ball(n, v(s * .07, 2.19, .655), .045, horn, 8, 5)
        for side in (1, -1): n.quad(v(s * .11, 1.93, .66), v(s * .15, 1.86, .64), v(s * .37, 1.95, .58), v(s * .27, 2.03, .60), v(0, 0, side), cream)
        ball(n, v(s * .035, 1.685, 1.385), .012, horn, 5, 3)
    for i in range(26): z = -.25 + i * .036; y = .16 + i * .0675; n.quad(v(0, y, z - .02), v(0, y + .067, z + .015), v(0, y + .09, z - .07), v(0, y + .02, z - .11), v(1, 0, 0), horn); n.quad(v(0, y, z - .02), v(0, y + .067, z + .015), v(0, y + .09, z - .07), v(0, y + .02, z - .11), v(-1, 0, 0), horn)
    base.write('giraffe.glb', dict(Paint=m, Neck=n))


# --- people in disguise -----------------------------------------------------------------------------------------

def reveller():
    """Carnival figure in the yellow and black of the town: jester's cap with bells, mask with a nose like a carrot, balloon on a stick."""
    m = Mesh(); gold, night, cream, red, wine = rgb('#f2b92c'), rgb('#26282e'), rgb('#f6e9d2'), rgb('#d22a26'), rgb('#a3303c')
    halves = lambda t, a: gold if (a * 6) % 1 < .5 else wine
    skin(m, [(v(0, .20, 0), .37, .33), (v(0, .24, 0), .36, .32), (v(0, .70, 0), .28, .25), (v(0, 1.02, 0), .215, .185), (v(0, 1.30, 0), .225, .175), (v(0, 1.42, 0), .12, .11)], halves, 24, 5)
    m.lathe(v(0, .985, 0), [(.225, 0), (.235, .03), (.225, .06)], lambda j: night, 18)
    for k in range(12):  # points of the skirt, each with a bell
        a = TAU * (k + .5) / 12; ball(m, v(math.cos(a) * .37, .19, math.sin(a) * .33), (.030, .030, .030), night, 6, 4)
    for y, r in ((1.42, .245), (1.455, .20)):  # ruff
        for k in range(14):
            a = TAU * k / 14; ball(m, v(math.cos(a) * r * .8, y, math.sin(a) * r * .72), (.062, .026, .055), cream if k % 2 else shade(cream, .86), 7, 4)
    ball(m, v(0, 1.62, .01), (.155, .175, .155), cream, 16, 9)
    skin(m, [(v(0, 1.60, .14), .034, .034), (v(0, 1.605, .27), .032, .032), (v(0, 1.635, .41), .018, .018), (v(0, 1.655, .48), .004, .004)], red, 9, 2)
    for s in (-1, 1):
        ball(m, v(s * .058, 1.675, .142), (.020, .024, .012), night, 7, 4); m.bar(v(s * .035, 1.722, .140), v(s * .085, 1.735, .120), .012, night)
        ball(m, v(s * .092, 1.580, .115), (.034, .026, .014), rgb('#e8705c'), 7, 4)
        side = gold if s < 0 else wine
        skin(m, [(v(s * .02, 1.735, -.01), .150, .150), (v(s * .06, 1.80, -.02), .125, .13), (v(s * .16, 1.92, -.03), .078, .08), (v(s * .29, 1.93, -.03), .045, .045), (v(s * .37, 1.83, -.03), .018, .018)], side, 12, 5)
        ball(m, v(s * .385, 1.80, -.03), (.036, .036, .036), rgb('#ffe27a'), 8, 5)
        up = s > 0
        skin(m, [(v(s * .20, 1.34, 0), .070, .075), (v(s * (.36 if up else .33), 1.42 if up else 1.10, .06), .072, .066), (v(s * (.42 if up else .30), 1.68 if up else .97, .14 if up else .22), .085, .06)], side, 9, 2)
        ball(m, v(s * (.425 if up else .29), 1.75 if up else .95, .15 if up else .29), .050, cream, 8, 5)
        skin(m, [(v(s * .10, .24, 0), .06, .06), (v(s * .10, .08, .01), .05, .055)], night if s < 0 else gold, 8, 2)
        skin(m, [(v(s * .10, .045, -.06), .05, .045), (v(s * .10, .045, .10), .055, .045), (v(s * .10, .07, .23), .025, .025), (v(s * .10, .13, .27), .008, .008)], wine if s < 0 else night, 8, 3)
    skin(m, [(v(0, 1.735, -.012), .163, .163), (v(0, 1.765, -.012), .163, .163)], night, 16, 1)
    for t in range(6):  # a wide grin
        x0, x1 = (t - 3) * .025, (t - 2) * .025; m.bar(v(x0, 1.515 + 4.5 * x0 * x0, .146 - x0 * x0), v(x1, 1.515 + 4.5 * x1 * x1, .146 - x1 * x1), .016, rgb('#8c2a22'))
    m.bar(v(.425, 1.62, .15), v(.47, 2.12, .20), .018, rgb('#6b4a2c'))
    ball(m, v(.485, 2.26, .215), (.115, .145, .115), rgb('#3b8edb'), 12, 8)
    base.write('reveller.glb', dict(Paint=m))


def snowman():
    m = Mesh(); snow, coal, blue = rgb('#eef3f6'), rgb('#1a1b1e'), rgb('#0d5bbf')
    for y, r in ((.46, .54), (1.13, .39), (1.68, .27)): ball(m, v(0, y, 0), (r, r * .94, r), lambda i, j: shade(snow, .93 + .07 * ((i * 7 + j * 3) % 4) / 3), 16, 10)
    for a in range(7): t = (a - 3) * .22; ball(m, v(math.sin(t) * .17, 1.585 - .05 * math.cos(t * 1.5), .245 - .03 * abs(t)), .017, coal, 6, 4)
    for s in (-1, 1): ball(m, v(s * .09, 1.75, .245), .030, coal, 7, 5); m.bar(v(s * .34, 1.24, 0), v(s * .86, 1.62 if s > 0 else 1.36, .10), .035, rgb('#5a4632'), 5); m.bar(v(s * .70, 1.50 if s > 0 else 1.33, .07), v(s * .80, 1.72 if s > 0 else 1.52, .02), .022, rgb('#5a4632'), 5)
    for y in (1.02, 1.18, 1.34): ball(m, v(0, y, .37 if y < 1.3 else .30), .026, coal, 6, 4)
    skin(m, [(v(0, 1.69, .25), .036, .036), (v(0, 1.685, .38), .024, .024), (v(0, 1.67, .50), .004, .004)], rgb('#ef7d22'), 8, 2)
    skin(m, [(v(0, 1.79, -.03), .275, .262), (v(0, 1.90, -.03), .235, .22), (v(0, 1.97, -.03), .12, .11), (v(0, 1.985, -.03), .01, .01)], lambda t, a: rgb('#f4f4f0') if .20 < a < .30 or .70 < a < .80 else blue, 18, 3)
    m.quad(v(-.17, 1.80, .20), v(.17, 1.80, .20), v(.12, 1.90, .42), v(-.12, 1.90, .42), UP, blue); m.quad(v(-.17, 1.80, .20), v(.17, 1.80, .20), v(.12, 1.90, .42), v(-.12, 1.90, .42), -UP, shade(blue, .7))
    m.lathe(v(0, 1.40, 0), [(.255, -.02), (.285, .03), (.275, .09), (.235, .11)], lambda j: rgb('#d32f2f'), 18)
    m.quad(v(.10, 1.42, .26), v(.21, 1.42, .23), v(.24, 1.06, .37), v(.12, 1.06, .40), v(0, 0, 1), rgb('#d32f2f'))
    base.write('snowman.glb', dict(Paint=m))


# --- the old circuit ------------------------------------------------------------------------------------------------

def racer():
    """Single-seater from the days when the circuit still came past the town."""
    m = Mesh(); green, gold, steel, dark = rgb('#0f5a3c'), rgb('#f0c23c'), rgb('#c8cdd0'), rgb('#1a1c1f')
    stripe = lambda t, a: gold if abs(a - .25) < .045 else green
    skin(m, [(v(0, .52, 1.95), .13, .09), (v(0, .53, 1.85), .20, .14), (v(0, .54, 1.30), .29, .21), (v(0, .55, .60), .345, .27), (v(0, .54, -.10), .36, .28), (v(0, .53, -.55), .33, .27), (v(0, .52, -.80), .26, .21)], stripe, 22, 5)
    ball(m, v(0, .52, 1.965), (.125, .085, .02), dark, 14, 5)
    ball(m, v(0, .80, -.12), (.25, .035, .40), dark, 16, 5)
    for s in (-1, 1): m.quad(v(s * .24, .80, .28), v(s * .05, .80, .42), v(s * .04, 1.02, .30), v(s * .19, 1.0, .18), v(0, .3, 1), rgb('#aebfc8')); m.quad(v(s * .24, .80, .28), v(s * .05, .80, .42), v(s * .04, 1.02, .30), v(s * .19, 1.0, .18), v(0, .3, -1), rgb('#aebfc8'))
    # Engine in the open, eight pipes that come together in two.
    m.box((-.20, .42, -1.35), (.20, .72, -.72), rgb('#7d8286'))
    for i in range(4):
        for s in (-1, 1):
            z = -.80 - i * .14
            m.bar(v(s * .10, .70, z), v(s * .10, .90, z), .075, steel, 8); m.bar(v(s * .20, .60, z), v(s * .31, .56, z - .10), .05, rgb('#b89a78'), 6); m.bar(v(s * .31, .56, z - .10), v(s * .22, .50, -1.75), .05, rgb('#b89a78'), 6)
    for s in (-1, 1): m.bar(v(s * .22, .50, -1.70), v(s * .24, .56, -2.35), .10, rgb('#8d7a66'), 8)
    for z, w in ((1.32, .74), (-1.18, .72)):
        for y in (.42, .62): m.bar(v(-w, .36 + (y - .42) * .2, z), v(w, .36 + (y - .42) * .2, z), .03, steel); m.bar(v(-w, .34, z), v(w, y, z + .12), .02, steel)
    ball(m, v(0, .86, -.22), (.21, .16, .17), rgb('#e9e4d6'), 12, 7); ball(m, v(0, 1.06, -.19), (.135, .15, .155), rgb('#f3f1ea'), 14, 8)
    ball(m, v(0, 1.045, -.075), (.105, .045, .05), rgb('#20262c'), 10, 5); m.bar(v(-.12, 1.10, -.05), v(.12, 1.10, -.05), .025, rgb('#d32f2f'))
    for s in (-1, 1):
        c = v(s * .352, .56, .02); m.quad(c + v(0, -.15, -.17), c + v(0, -.15, .17), c + v(0, .15, .17), c + v(0, .15, -.17), v(s, 0, 0), rgb('#f3f1ea'))
        for a, b in ((v(0, .09, -.05), v(0, .09, .06)), (v(0, .09, .06), v(0, -.09, .06)), (v(0, 0, -.03), v(0, 0, .06)), (v(0, -.09, -.05), v(0, -.09, .06))): m.bar(c + v(s * .004, 0, 0) + a * v(1, 1, -s), c + v(s * .004, 0, 0) + b * v(1, 1, -s), .028, dark)
    w = Mesh()
    ring = [(.0, -.10), (.17, -.11), (.20, -.13), (.30, -.135), (.335, -.10), (.335, .10), (.30, .135), (.20, .13), (.17, .11), (.0, .10)]
    rows = [[v(y, r * math.cos(TAU * k / 20), r * math.sin(TAU * k / 20)) for r, y in ring] for k in range(21)]
    w.grid(rows, lambda i, j: dark if 2 <= j <= 6 else gold if j in (1, 7) else shade(steel, .8 + .2 * (i % 2)), lambda p: v(np.sign(p[0]) * .6 if abs(p[0]) > .09 else 0, p[1] * 3, p[2] * 3))
    base.write('racer.glb', dict(Paint=m, Wheel=w))


# --- stone and slate --------------------------------------------------------------------------------------------------

def falls():
    """Rock face, 34 m wide and 17 m high, with a notch where the water comes over. Origin at the foot, face towards +z."""
    m = Mesh(); W, H = 41, 17
    noise = lambda s: np.interp(np.linspace(0, 1, W), np.linspace(0, 1, s), rng.normal(size=s))
    depth = np.zeros((H, W)); bumps = [noise(9) for _ in range(H)]
    for i in range(H):
        layer = (i * 2) // 3
        depth[i] = -i * .38 + np.array(bumps[layer]) * .75 + rng.normal(size=W) * .16 + (.35 if i % 3 == 0 else 0)
    x = np.linspace(-20, 20, W); top = 17.0 - .012 * x ** 2 * .9 - 2.4 * np.exp(-(x / 3.1) ** 2)
    notch = np.exp(-(x / 3.4) ** 2)
    rows = [[v(x[j], top[j] * i / (H - 1), depth[i, j] - 1.6 * notch[j]) for j in range(W)] for i in range(H)]
    stone = [rgb('#6d6a63'), rgb('#5b5851'), rgb('#7d796f'), rgb('#4c4b46')]; moss = rgb('#4e6238')
    tone = np.array([noise(12) for _ in range(H)]) * .05 + rng.normal(size=(H, 1)) * .09 + rng.normal(size=(H, W)) * .025
    green = np.array([noise(8) for _ in range(H)])
    m.grid(rows, lambda i, j: shade(moss, 1 + tone[i, j]) if green[i, j] + (i - 13) * .55 > .9 else shade(stone[0], .95 + tone[i, j] - (.16 if i % 3 == 2 else 0)), lambda p: v(0, .2, 1), smooth=False)
    for j in range(W - 1):  # grass on top, running back into the hill
        a, b = rows[-1][j], rows[-1][j + 1]; m.quad(a, b, b + v(0, .6, -14), a + v(0, .6, -14), UP, moss)
    for _ in range(46):
        a = rng.uniform(-17, 17); z = rng.uniform(1.0, 8.5); r = rng.uniform(.35, 1.5) * (1.1 if abs(a) > 5 else .6)
        ball(m, v(a, r * .18 - .1, z), (r, r * .72, r * .9), stone[rng.integers(4)], 7, 5)
    base.write('falls.glb', dict(Paint=m))


def slate_roof(m, x0, x1, z0, z1, y, tall, color, inset=0.0, hip=True):
    """Ridge along x."""
    zm = (z0 + z1) / 2; e = .45
    a, b, c, d = v(x0 - e, y, z1 + e), v(x1 + e, y, z1 + e), v(x1 + e, y, z0 - e), v(x0 - e, y, z0 - e)
    r0, r1 = v(x0 + (inset if hip else -e), y + tall, zm), v(x1 - (inset if hip else -e), y + tall, zm)
    m.quad(a, b, r1, r0, v(0, 1, 1), color); m.quad(c, d, r0, r1, v(0, 1, -1), shade(color, .85))
    m.triangle(b, c, r1, v(1, .5 if hip else 0, 0), shade(color, .93) if hip else rgb('#b9ae9a')); m.triangle(d, a, r0, v(-1, .5 if hip else 0, 0), shade(color, .93) if hip else rgb('#b9ae9a'))


def windows(m, g, x0, x1, z, y, n, w, h, face, frame, lit=0.0):
    for i in range(n):
        x = x0 + (i + .5) * (x1 - x0) / n
        o = v(x, y, z) if face[2] else v(z, y, x)
        s = v(1, 0, 0) if face[2] else v(0, 0, 1)
        p = [o - s * (w / 2 + .14) + face * .03, o + s * (w / 2 + .14) + face * .03]
        m.quad(p[0] - UP * .14, p[1] - UP * .14, p[1] + UP * (h + .2), p[0] + UP * (h + .2), face, frame)
        q = [o - s * w / 2 + face * .06, o + s * w / 2 + face * .06]
        glow = rng.random() < lit
        (m if glow else g).quad(q[0], q[1], q[1] + UP * h, q[0] + UP * h, face, rgb('#f6d58a') if glow else rgb('#2c3a46'))
        for t in (1 / 3, 2 / 3): m.bar(q[0] + UP * h * t + face * .02, q[1] + UP * h * t + face * .02, .06, frame)
        m.bar(o + face * .08, o + UP * h + face * .08, .07, frame)


def abbey():
    """Long red wings under slate around a court, with the gate tower: Villers Pratte has an abbey, as Stavelot has. 74 x 40 m, front +z."""
    m, g = Mesh(), Mesh(); red, white, slate, stone = rgb('#a8432f'), rgb('#ece4d2'), rgb('#4b525c'), rgb('#a59a86')
    for x0, x1, z0, z1 in ((-37, 37, 14, 26), (-37, -25, -14, 14), (25, 37, -14, 14)):
        m.box((x0, -3, z0), (x1, 9.4, z1), red); m.box((x0 - .1, -3, z0 - .1), (x1 + .1, .9, z1 + .1), stone); m.box((x0 - .15, 9.2, z0 - .15), (x1 + .15, 9.7, z1 + .15), white)
        if x1 - x0 > 20: slate_roof(m, x0, x1, z0, z1, 9.7, 6.2, slate, 5.0)
        else:
            t = Mesh(); slate_roof(t, z0, z1, x0, x1, 9.7, 6.2, slate, 0, False)
            for k in range(0, len(t.p), 3): m.tri(*[v(p[2], p[1], p[0]) for p in t.p[k:k + 3]], *[v(n[2], n[1], n[0]) for n in t.n[k:k + 3]], t.c[k])
    for y in (1.6, 5.5):
        windows(m, g, -36, -6, 26, y, 9, 1.25, 2.5, v(0, 0, 1), white, .35); windows(m, g, 6, 36, 26, y, 9, 1.25, 2.5, v(0, 0, 1), white, .35)
        for x, f in ((-37, -1), (37, 1)): windows(m, g, -13, 25, x, y, 9, 1.25, 2.5, v(f, 0, 0), white, .3)
    for k in range(-4, 5):  # dormers
        if abs(k) < 1: continue
        x = k * 7.6; m.box((x - .9, 10.6, 22.6), (x + .9, 12.8, 25.4), white); m.quad(v(x - 1.1, 12.7, 25.6), v(x + 1.1, 12.7, 25.6), v(x + 1.1, 13.6, 22.0), v(x - 1.1, 13.6, 22.0), v(0, 1, .4), slate); g.quad(v(x - .6, 11, 25.43), v(x + .6, 11, 25.43), v(x + .6, 12.4, 25.43), v(x - .6, 12.4, 25.43), v(0, 0, 1), rgb('#2c3a46'))
    # Gate tower of older stone.
    m.box((-5, -3, 13.4), (5, 21, 27.4), stone)
    for i in range(10):
        for y in range(0, 21, 2): m.box((-5.06 + i * 1.02, y + (i % 2), 27.4), (-5.06 + i * 1.02 + .9, y + .9 + (i % 2), 27.46), shade(stone, .84 + .22 * rng.random()))
    m.box((-2.2, -3, 27.3), (2.2, 5.0, 27.5), rgb('#3a2c22'))
    for y in (9, 14.5): windows(m, g, -4, 4, 27.5, y, 2, 1.0, 3.2, v(0, 0, 1), white)
    q = [v(-5.6, 21, 26.0 + 2.0), v(5.6, 21, 28.0), v(5.6, 21, 12.8), v(-5.6, 21, 12.8)]; mid = [v(-2.6, 26, 23), v(2.6, 26, 23), v(2.6, 26, 17.8), v(-2.6, 26, 17.8)]; tip = v(0, 41, 20.4)
    for i in range(4):
        n = (i + 1) % 4; out = (q[i] + q[n]) / 2 - v(0, 21, 20.4); m.quad(q[i], q[n], mid[n], mid[i], out + UP * 4, shade(slate, 1 - .05 * i)); m.triangle(mid[i], mid[n], tip, out + UP, shade(slate, 1.04 - .05 * i))
    ball(m, tip + v(0, .3, 0), .45, rgb('#e9c95a'), 8, 6); m.bar(tip, tip + v(0, 2.6, 0), .12, rgb('#e9c95a')); m.bar(tip + v(-.7, 1.7, 0), tip + v(.7, 1.7, 0), .12, rgb('#e9c95a'))
    for x in (0,): m.box((x - 1.3, 17.6, 27.4), (x + 1.3, 20.2, 27.55), rgb('#f1ead8')); m.bar(v(0, 18.9, 27.6), v(0, 19.9, 27.6), .12, rgb('#1b1c20')); m.bar(v(0, 18.9, 27.6), v(.7, 18.6, 27.6), .12, rgb('#1b1c20'))
    base.write('abbey.glb', dict(Paint=m, Glass=g))


def chalet():
    """Second home of the GO: a chalet the size of a hotel, with a helipad on the roof of the garage and a hot tub. 40 x 20 m, front +z."""
    m, g = Mesh(), Mesh(); wood, dark, stone, roof, gold = rgb('#9a6236'), rgb('#6b4022'), rgb('#8b857a'), rgb('#3b4048'), rgb('#e8b53a')
    m.box((-17, -6, -9), (17, 3.6, 8), stone)
    for i in range(18):
        for y in range(-1, 4): m.box((-17 + i * 1.9 + (y % 2) * .8, y * .95 - .2, 8), (-17 + i * 1.9 + 1.6 + (y % 2) * .8, y * .95 + .55, 8.08), shade(stone, .82 + .28 * rng.random()))
    m.box((-16, 3.6, -8.5), (16, 10.4, 7.2), wood)
    for y in np.arange(4.0, 10.4, .62): m.box((-16.06, y, 7.2), (16.06, y + .10, 7.28), dark)
    # One great gable over the full width.
    P = [v(-16, 10.4, 7.2), v(16, 10.4, 7.2), v(0, 20.4, 7.2)]; m.triangle(*P, v(0, 0, 1), wood); m.triangle(P[0] * v(1, 1, 0) + v(0, 0, -8.5), P[1] * v(1, 1, 0) + v(0, 0, -8.5), P[2] * v(1, 1, 0) + v(0, 0, -8.5), v(0, 0, -1), wood)
    for y in np.arange(10.9, 20, .62): h = 16 * (20.4 - y) / 10; m.box((-h, y, 7.2), (h, y + .10, 7.28), dark)
    for s in (-1, 1):
        a, b, c, d = v(s * 20, 7.6, 11.4), v(0, 21.0, 11.4), v(0, 21.0, -11), v(s * 20, 7.6, -11)
        m.quad(a, b, c, d, v(s, 1.4, 0), roof); m.quad(a, b, c, d, v(-s, -1.4, 0), dark); m.bar(a + v(0, -.15, 0), b + v(0, -.15, 0), .55, dark); m.bar(d, c, .5, dark)
        for k in range(1, 7): q = a + (b - a) * k / 7; m.bar(q + v(0, -.35, 0), q + v(0, -.35, -3.4), .28, dark)
        windows(m, g, *sorted((s * 1.5, s * 15.5)), 7.3, 4.6, 5, 1.9, 2.3, v(0, 0, 1), rgb('#efe6d2'), .8); windows(m, g, *sorted((s * 1.5, s * 15.5)), 7.3, 7.7, 5, 1.9, 1.9, v(0, 0, 1), rgb('#efe6d2'), .7); windows(m, g, *sorted((s * 3.4, s * 16)), 8.1, .3, 4, 1.9, 2.4, v(0, 0, 1), rgb('#efe6d2'), .6)
    m.quad(v(-5.6, 11.0, 7.34), v(5.6, 11.0, 7.34), v(2.2, 17.2, 7.34), v(-2.2, 17.2, 7.34), v(0, 0, 1), rgb('#f6d58a'))
    for k in range(-3, 4): m.bar(v(k * 1.6, 11, 7.42), v(k * .62, 17.2, 7.42), .14, dark)
    for y in (13, 15): h = 5.6 - (y - 11) * .548; m.bar(v(-h, y, 7.42), v(h, y, 7.42), .14, dark)
    for y in (7.1, 10.6):  # balconies
        h = 16 if y < 9 else 15; m.box((-h, y - .25, 7.2), (h, y, 9.3), dark); m.bar(v(-h, y + 1.0, 9.2), v(h, y + 1.0, 9.2), .16, dark)
        for i in range(int(h * 2 / .8)): x = -h + .4 + i * .8; m.box((x - .24, y, 9.14), (x + .24, y + .92, 9.22), wood)
        for i in range(int(h / 1.6)): x = -h + 1.2 + i * 3.2; m.box((x - .9, y + .60, 9.22), (x + .9, y + .86, 9.5), rgb('#7a2a2a')); [ball(m, v(x + q * .3, y + .96, 9.38), .17, (rgb('#e03a4a'), rgb('#f4f0ea'), rgb('#e8b53a'))[(q + i) % 3], 6, 4) for q in range(-2, 3)]
    m.box((-1.6, 20.0, -4.6), (.2, 24.0, -2.8), stone); m.box((7.5, 14.2, -4.6), (9.1, 20.0, -3.0), stone)
    # Garage with the helipad, because of course.
    m.box((19, -6, -8), (37, 3.4, 9), stone); m.box((18.4, 3.4, -8.6), (37.6, 3.9, 9.6), rgb('#565c60'))
    for i in range(4): m.box((20.0 + i * 4.2, -.3, 9.0), (23.4 + i * 4.2, 2.6, 9.1), dark)
    disc = [[v(28 + r * math.cos(TAU * k / 32), 3.93, .5 + r * math.sin(TAU * k / 32)) for r in (0, 6.4, 7.0, 7.7)] for k in range(33)]
    m.grid(disc, lambda i, j: (rgb('#3f464a'), rgb('#f2f0e6'), rgb('#3f464a'))[j], lambda p: UP, smooth=False)
    for a, b in ((v(26, 0, -2.4), v(26, 0, 3.4)), (v(30, 0, -2.4), v(30, 0, 3.4)), (v(26, 0, .5), v(30, 0, .5))): m.bar(a + v(0, 3.95, 0), b + v(0, 3.95, 0), .9, rgb('#f2f0e6'))
    # Hot tub on the terrace, steaming in the game.
    m.box((-24, -6, -2), (-17, .0, 10), stone); m.lathe(v(-20.5, 0, 5), [(1.75, 0), (1.80, .95), (1.62, .98), (1.55, .75)], lambda j: dark if j == 0 else wood, 22)
    m.grid([[v(-20.5 + r * math.cos(TAU * k / 20), .78, 5 + r * math.sin(TAU * k / 20)) for r in (0, 1.6)] for k in range(21)], rgb('#7fc6cf'), lambda p: UP)
    base.write('chalet.glb', dict(Paint=m, Glass=g))


def velodrome():
    """The hall in the valley: wooden bowl under a low shell. Ellipse of 104 x 78 m, origin in the middle of the front, front +z."""
    m, g = Mesh(), Mesh(); wood, navy, gold, roof, white = rgb('#b98a55'), rgb('#142a43'), rgb('#f2c05e'), rgb('#c9ced2'), rgb('#eef0ee')
    A, B, N = 52.0, 39.0, 96; c = v(0, 0, -B + 5)
    P = lambda a, r, y: c + v(math.cos(a) * A * r, y, math.sin(a) * B * r)
    ang = [TAU * k / N for k in range(N + 1)]
    out = lambda p: v((p[0] - c[0]) / A, 0, (p[2] - c[2]) / B)
    doors = lambda a: P(a, .945, 0)[2] > -14 and abs(P(a, .945, 0)[0]) < 23
    glass = [a for a in np.roll(ang[:-1], -next(k for k in range(N) if doors(ang[k]) and not doors(ang[(k + 1) % N])) - 1) if not doors(a)]
    g.grid([[P(a, .945, -2), P(a, .945, 5.4)] for a in glass], rgb('#22394e'), out)
    m.grid([[P(a, .97, 5.4), P(a, 1.0, 6.4), P(a, 1.045, 9.6), P(a, 1.075, 12.8)] for a in ang], lambda i, j: shade(wood, .82 + .10 * (i % 3) + .05 * j), out, smooth=False)
    m.grid([[P(a, 1.075, 12.8), P(a, 1.085, 13.1), P(a, 1.085, 14.2), P(a, 1.05, 14.6)] for a in ang], lambda i, j: gold if j == 0 else navy, out)
    rows = [[P(a, r, 14.6 + 8.4 * math.cos(r / 1.05 * math.pi / 2) ** .8) for r in np.linspace(1.05, 0, 12)] for a in ang]
    m.grid(rows, lambda i, j: navy if i % 8 == 0 else (white if j == 5 else shade(roof, .93 + .07 * (i % 2))), lambda p: UP * .6 + out(p))
    for k in range(0, N, 3):
        foot = P(ang[k], .985, -2)
        if foot[2] < -14 or abs(foot[0]) > 23: m.bar(foot, P(ang[k], 1.06, 12.6), .42, shade(wood, .62), 4)  # not in front of the doors
    m.grid([[P(a, 1.12, -.02), P(a, .9, -.02)] for a in ang], rgb('#8c8a84'), lambda p: UP)
    base.write('velodrome.glb', dict(Paint=m, Glass=g))


JOBS = dict(boar=boar, piglet=lambda: boar('piglet.glb', True), deer=deer, giraffe=giraffe, reveller=reveller, snowman=snowman, racer=racer, falls=falls, abbey=abbey, chalet=chalet, velodrome=velodrome)
if __name__ == '__main__':
    for name in sys.argv[1:] or JOBS: JOBS[name]()
