"""Landmarks beside the road: the yacht of the GO (Tour d'Ambiance), Château d'Ambiance,
and the train of the level crossing. Everything is computed here, no Blender needed.

python3 build_landmarks.py      (needs numpy and Pillow)

Writes GLBs with up to two meshes: "Paint" (colour per vertex) and "Glass". The game puts
its own materials on them. Metres, y up, front or bow towards +z, +x is the left side.
"""
from pathlib import Path
import json
import math
import struct
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1]
OUT = ASSETS / 'roubaix_tour'
TAU = math.tau
UP = np.array([0.0, 1.0, 0.0])


def v(*p): return np.array(p, float)


def rgb(value): return tuple(int(value[i:i + 2], 16) for i in (1, 3, 5))


class Mesh:
    def __init__(self):
        self.p, self.n, self.c = [], [], []

    def tri(self, a, b, c, na, nb, nc, color):
        """Counterclockwise seen from the side the normals point to."""
        if np.dot(np.cross(b - a, c - a), na + nb + nc) < 0:
            b, c, nb, nc = c, b, nc, nb
        self.p += [a, b, c]
        self.n += [na, nb, nc]
        self.c += [color] * 3

    def quad(self, a, b, c, d, facing, color):
        n = np.cross(c - a, d - b)
        size = np.linalg.norm(n)
        if size < 1e-9: return
        n = n / size
        if np.dot(n, facing) < 0: n = -n
        self.tri(a, b, c, n, n, n, color)
        self.tri(a, c, d, n, n, n, color)

    def triangle(self, a, b, c, facing, color):
        n = np.cross(b - a, c - a)
        n = n / max(np.linalg.norm(n), 1e-9)
        if np.dot(n, facing) < 0: n = -n
        self.tri(a, b, c, n, n, n, color)

    def box(self, lo, hi, color, bottom=False):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        P = lambda i, j, k: v((x0, x1)[i], (y0, y1)[j], (z0, z1)[k])
        self.quad(P(0, 0, 0), P(1, 0, 0), P(1, 1, 0), P(0, 1, 0), v(0, 0, -1), color)
        self.quad(P(0, 0, 1), P(1, 0, 1), P(1, 1, 1), P(0, 1, 1), v(0, 0, 1), color)
        self.quad(P(0, 0, 0), P(0, 0, 1), P(0, 1, 1), P(0, 1, 0), v(-1, 0, 0), color)
        self.quad(P(1, 0, 0), P(1, 0, 1), P(1, 1, 1), P(1, 1, 0), v(1, 0, 0), color)
        self.quad(P(0, 1, 0), P(1, 1, 0), P(1, 1, 1), P(0, 1, 1), UP, color)
        if bottom: self.quad(P(0, 0, 0), P(1, 0, 0), P(1, 0, 1), P(0, 0, 1), -UP, color)

    def bar(self, a, b, width, color, sides=4):
        axis = (b - a) / np.linalg.norm(b - a)
        u = np.cross(axis, UP if abs(axis[1]) < .95 else v(1, 0, 0))
        u /= np.linalg.norm(u)
        w = np.cross(axis, u)
        ring = [u * math.cos(TAU * (i + .5) / sides) + w * math.sin(TAU * (i + .5) / sides) for i in range(sides)]
        r = width / 2 / math.cos(math.pi / sides)
        for i in range(sides):
            m, n = ring[i] * r, ring[(i + 1) % sides] * r
            self.quad(a + m, a + n, b + n, b + m, m + n, color)

    def grid(self, points, color, outward, smooth=True):
        """points[i][j] on a curved surface; outward(point) says which side you see. color may be a function of (i, j)."""
        P = np.asarray(points, float)
        di, dj = np.gradient(P, axis=0), np.gradient(P, axis=1)
        N = np.cross(di, dj)
        size = np.linalg.norm(N, axis=2, keepdims=True)
        N = N / np.maximum(size, 1e-9)
        for i in range(P.shape[0] - 1):
            for j in range(P.shape[1] - 1):
                a, b, c, d = P[i, j], P[i + 1, j], P[i + 1, j + 1], P[i, j + 1]
                centre = (a + b + c + d) / 4
                want = outward(centre)
                paint = color(i, j) if callable(color) else color
                if not smooth:
                    self.quad(a, b, c, d, want, paint)
                    continue
                flat = np.cross(c - a, d - b)
                length = np.linalg.norm(flat)
                if length < 1e-9: continue
                flat = flat / length * (1 if np.dot(flat, want) >= 0 else -1)
                ns = []
                for n in (N[i, j], N[i + 1, j], N[i + 1, j + 1], N[i, j + 1]):
                    n = n if np.dot(n, flat) >= 0 else -n
                    ns.append(n if np.dot(n, flat) > .35 else flat)
                if np.linalg.norm(np.cross(b - a, c - a)) > 1e-9: self.tri(a, b, c, ns[0], ns[1], ns[2], paint)
                if np.linalg.norm(np.cross(c - a, d - a)) > 1e-9: self.tri(a, c, d, ns[0], ns[2], ns[3], paint)

    def lathe(self, centre, profile, color, sides=20):
        """profile: (radius, height) from bottom to top."""
        rows = [[centre + v(r * math.cos(TAU * k / sides), y, r * math.sin(TAU * k / sides)) for r, y in profile] for k in range(sides + 1)]
        self.grid(rows, color if not callable(color) else (lambda i, j: color(j)), lambda p: v(p[0] - centre[0], .15, p[2] - centre[2]))

    def prism(self, plan, y0, y1, side, top, plan_top=None, bottom=None, smooth=False):
        """Upright body on a plan [(x, z), ...]; plan_top lets the walls lean."""
        low = [v(x, y0, z) for x, z in plan]
        high = [v(x, y1, z) for x, z in (plan_top or plan)]
        middle = sum(low) / len(low)
        n = len(plan)
        if smooth:
            self.grid([[low[i % n], high[i % n]] for i in range(n + 1)], side, lambda p: (p - middle) * v(1, 0, 1))
        else:
            for i in range(n):
                j = (i + 1) % n
                e = low[j] - low[i]
                out = np.cross(e, UP)
                if np.dot(out, (low[i] + low[j]) / 2 - middle) < 0: out = -out
                self.quad(low[i], low[j], high[j], high[i], out, side)
        centre = sum(high) / n
        for i in range(n):
            if top: self.triangle(centre, high[i], high[(i + 1) % n], UP, top)
            if bottom: self.triangle(middle, low[i], low[(i + 1) % n], -UP, bottom)


def write(name, meshes):
    """A plain GLB: one node per mesh, positions, normals and colours."""
    blob, views, accessors, nodes, gl = bytearray(), [], [], [], []

    def add(data, kind, component, target, extra=None, normalized=False):
        while len(blob) % 4: blob.append(0)
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=len(data.tobytes()), target=target))
        blob.extend(data.tobytes())
        entry = dict(bufferView=len(views) - 1, componentType=component, count=len(data), type=kind, **(extra or {}))
        if normalized: entry['normalized'] = True
        accessors.append(entry)
        return len(accessors) - 1
    total = 0
    for key, mesh in meshes.items():
        if not mesh.p: continue
        p, n = np.array(mesh.p, np.float32), np.array(mesh.n, np.float32)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        c = np.c_[np.array(mesh.c, np.uint8), np.full(len(p), 255, np.uint8)]
        table = np.concatenate([np.round(p, 4).view(np.uint8).reshape(len(p), -1), np.round(n, 3).astype(np.float32).view(np.uint8).reshape(len(p), -1), c], axis=1)
        _, first, index = np.unique(table, axis=0, return_index=True, return_inverse=True)
        p, n, c = p[first], n[first], c[first]
        index = index.reshape(-1).astype(np.uint32)
        total += len(index) // 3
        at = dict(POSITION=add(p, 'VEC3', 5126, 34962, dict(min=p.min(0).tolist(), max=p.max(0).tolist())),
                  NORMAL=add(n, 'VEC3', 5126, 34962), COLOR_0=add(c, 'VEC4', 5121, 34962, normalized=True))
        gl.append(dict(name=key, primitives=[dict(attributes=at, indices=add(index, 'SCALAR', 5125, 34963), material=0)]))
        nodes.append(dict(name=key, mesh=len(gl) - 1))
    while len(blob) % 4: blob.append(0)
    doc = dict(asset=dict(version='2.0', generator='build_landmarks.py'), scene=0, scenes=[dict(nodes=list(range(len(nodes))))], nodes=nodes, meshes=gl,
               materials=[dict(name='colour', pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=.6))], accessors=accessors, bufferViews=views, buffers=[dict(byteLength=len(blob))])
    text = json.dumps(doc, separators=(',', ':')).encode()
    text += b' ' * (-len(text) % 4)
    with open(OUT / name, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(text) + len(blob)))
        f.write(struct.pack('<II', len(text), 0x4E4F534A) + text)
        f.write(struct.pack('<II', len(blob), 0x004E4942) + bytes(blob))
    print(name, total, 'triangles', 28 + len(text) + len(blob), 'bytes')


# --- the yacht -------------------------------------------------------------------------------

LONG, BEAM = 118.0, 17.0
STERN, BOW = -LONG / 2, LONG / 2
NAVY, GOLD, WHITE, TEAK = rgb('#13234b'), rgb('#e8b53a'), rgb('#e6e9ea'), rgb('#a57b49')
SHADE, GLASS, STEEL = rgb('#cfd5d8'), rgb('#141d29'), rgb('#dfe4e6')


def deck_half(z):
    """Half width of the main deck."""
    t = (z - STERN) / LONG
    if t < .10: return BEAM / 2 * (.90 + .10 * math.sin(t / .10 * math.pi / 2))
    if t < .52: return BEAM / 2
    k = (t - .52) / .48
    return BEAM / 2 * max(0.0, 1 - k ** 2.3) ** .82


def deck_y(z):
    """The deck climbs towards the bow."""
    return 4.4 + 2.5 * max(0.0, (z - 6.0) / (BOW - 6.0)) ** 1.6


def rounded(z0, z1, half, nose, n=9, stern=1.2):
    """Plan of a deck house: straight sides, a rounded front of `nose` metres, clipped corners behind."""
    points = [(half, z0 + stern), (half, z1 - nose)]
    points += [(half * math.cos(math.pi / 2 * i / n), z1 - nose + nose * math.sin(math.pi / 2 * i / n)) for i in range(1, n)]
    points += [(0.0, z1)]
    points += [(-x, z) for x, z in reversed(points[:-1])]
    points += [(-half + stern, z0), (half - stern, z0)]
    return points


def rail(out, plan, y, height=1.0, step=2.0, closed=True, skip=None, color=STEEL):
    pts = [v(x, y, z) for x, z in plan]
    if closed: pts.append(pts[0])
    for a, b in zip(pts, pts[1:]):
        if skip and skip((a + b) / 2): continue
        for h in (height, height * .55): out.bar(a + UP * h, b + UP * h, .055, color)
        n = max(1, round(np.linalg.norm(b - a) / step))
        for i in range(n): out.bar(a + (b - a) * i / n, a + (b - a) * i / n + UP * height, .05, color)


def yacht():
    paint, glass = Mesh(), Mesh()
    # Hull: sections from stern to bow, wide at the deck, sharp at the water.
    stations = [STERN + LONG * t for t in list(np.linspace(0, .5, 9)) + list(np.linspace(.54, .94, 12)) + [.965, .985, 1.0]]
    levels = [(-1.3, .80), (0.0, .90), (.35, .92), (1.4, .955), (2.6, .98), (None, 1.0), ('top', 1.0)]
    for side in (-1, 1):
        rows = []
        for z in stations:
            half, top = deck_half(z), deck_y(z)
            t = (z - STERN) / LONG
            sharp = max(0.0, (t - .52) / .48)
            row = []
            for y, share in levels:
                height = top - .75 if y is None else top + .0 if y == 'top' else y
                u = min(1.0, max(0.0, height / top))
                pull = (1 - u) * sharp ** 1.5
                # The bow leans forward: the waterline ends nine metres earlier.
                row.append(v(side * half * share * (1 - .62 * pull) * (1.0 if u >= 1 else 1 - .16 * pull), height, z - 9.5 * (1 - u) * sharp ** 3))
            rows.append(row)
        band = [GOLD, GOLD, NAVY, NAVY, NAVY, WHITE]
        paint.grid(rows, lambda i, j: band[j] if j != 1 else rgb('#c8972a'), lambda p, s=side: v(s, .05, .02 + .4 * max(0, p[2] / BOW)))
        # Bulwark on the foredeck.
        front = [z for z in stations if z > 14]
        paint.grid([[v(side * deck_half(z), deck_y(z), z), v(side * deck_half(z) * 1.01, deck_y(z) + .95 * min(1, (z - 14) / 10), z)] for z in front], WHITE, lambda p, s=side: v(s, 0, .3))
        paint.grid([[v(side * deck_half(z) * .985, deck_y(z), z), v(side * deck_half(z) * .985, deck_y(z) + .95 * min(1, (z - 14) / 10), z)] for z in front], SHADE, lambda p, s=side: v(-s, 0, -.3))
        # Portholes: a row of long dark windows in the hull.
        for i in range(17):
            z = -44 + i * 5.1
            if -20 < z < 22 and side < 0: continue  # Behind the banner.
            x = side * (deck_half(z) * .968 + .05)
            glass.quad(v(x, 2.0, z), v(x, 2.0, z + 3.0), v(x, 2.75, z + 3.0), v(x, 2.75, z), v(side, 0, 0), GLASS)
    # Transom with a bathing platform.
    w = deck_half(STERN)
    paint.quad(v(-w, -1.3, STERN), v(w, -1.3, STERN), v(w, 4.4, STERN), v(-w, 4.4, STERN), v(0, 0, -1), NAVY)
    paint.box((-w * .96, .25, STERN - 3.6), (w * .96, .62, STERN), TEAK)
    paint.box((-w * .97, -.4, STERN - 3.7), (w * .97, .25, STERN), WHITE)
    for i in range(14):  # Two flights of steps down to it.
        for side in (-1, 1):
            paint.box((side * 6.2 - 1.1, .6 + i * .27, STERN - 2.6 + i * .19), (side * 6.2 + 1.1, .87 + i * .27, STERN - 2.4 + i * .19), WHITE)
    # Main deck.
    zs = np.linspace(STERN, BOW, 40)
    for a, b in zip(zs, zs[1:]):
        paint.quad(v(-deck_half(a), deck_y(a), a), v(deck_half(a), deck_y(a), a), v(deck_half(b), deck_y(b), b), v(-deck_half(b), deck_y(b), b), UP, TEAK)
    # Deck houses, each smaller than the one below, with a ribbon of dark glass and an open terrace behind.
    floors = [(-31, 34, 7.2, 4.4, 7.7, 14), (-23, 27, 6.8, 8.0, 11.1, 12), (-13, 20, 6.0, 11.4, 14.3, 10), (-5, 13, 4.7, 14.6, 17.2, 8)]
    for k, (z0, z1, half, y0, y1, nose) in enumerate(floors):
        low, high = rounded(z0, z1, half, nose), rounded(z0 + .5, z1 - 1.7, half - .35, nose)
        paint.prism(low, y0, y1, WHITE, None, high)
        mix = lambda t, grow: [((a[0] * (1 - t) + b[0] * t) * grow, (a[1] * (1 - t) + b[1] * t) + (.04 if a[1] > 0 else -.04)) for a, b in zip(low, high)]
        h = y1 - y0
        glass.prism(mix(.30, 1.008), y0 + h * .30, y0 + h * .78, GLASS, None, mix(.78, 1.008))
        for i in range(1, 16):  # Thin posts between the panes.
            z = z0 + 2 + i * (z1 - nose - z0 - 2) / 16
            for side in (-1, 1):
                paint.box((side * (half - .16) - .05, y0 + h * .28, z - .08), (side * (half - .16) + .05, y0 + h * .80, z + .08), WHITE)
        # Roof: sticks out over the terrace below.
        back = [9.5, 8.5, 7.0, 2.0][k]
        roof = rounded(z0 - back, z1 + .4, half + .75, nose + .4)
        paint.prism(roof, y1, y1 + .32, WHITE, TEAK if k < 3 else WHITE, bottom=SHADE)
        paint.prism([(x * 1.004, z * 1.002) for x, z in roof], y1 + .06, y1 + .13, GOLD, None)
        if k < 3: rail(paint, roof, y1 + .32, 1.0, 2.2, skip=lambda p, lim=z1 - 2: p[2] > lim)
        for side in (-1, 1):  # Pillars of the terrace.
            for z in (z0 - back + 1.0, z0 - back * .45): paint.bar(v(side * (half + .2), y0 - .3, z), v(side * (half + .2), y1, z), .22, WHITE, 8)
    # Railing round the afterdeck; the two friends stand here.
    after = [(side * deck_half(z) * .985, z) for side, z in [(-1, -8), (-1, -30), (-1, -45), (-1, -56), (-1, STERN + .3), (1, STERN + .3), (1, -56), (1, -45), (1, -30), (1, -8)]]
    rail(paint, after, 4.4, 1.0, 1.9, closed=False)
    # Helicopter deck over the stern.
    c, r, y = v(0, 0, -49.0), 8.4, 9.3
    disc = [(c[0] + r * math.cos(TAU * (i + .5) / 8) / math.cos(math.pi / 8), c[2] + r * math.sin(TAU * (i + .5) / 8) / math.cos(math.pi / 8)) for i in range(8)]
    paint.prism(disc, y - .38, y, WHITE, rgb('#3e5a4c'), bottom=SHADE)
    paint.prism([(x * 1.006, (z - c[2]) * 1.006 + c[2]) for x, z in disc], y - .26, y - .14, GOLD, None)
    ring = lambda a, b, col, h: [paint.quad(*(c + v(q * math.cos(t), h, q * math.sin(t)) for q, t in ((a, TAU * i / 32), (b, TAU * i / 32), (b, TAU * (i + 1) / 32), (a, TAU * (i + 1) / 32))), UP, col) for i in range(32)]
    ring(5.3, 5.8, rgb('#f7d117'), y + .012)
    for lo, hi in [((-1.75, -2.2), (-1.05, 2.2)), ((1.05, -2.2), (1.75, 2.2)), ((-1.05, -.35), (1.05, .35))]:
        paint.quad(*(v(x, y + .014, c[2] + z) for x, z in ((lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1]))), UP, rgb('#f6f6f2'))
    for side in (-1, 1):
        for z, x in ((-55, 5.4), (-49, 7.0), (-43, 5.4)): paint.bar(v(side * x, 4.4, z), v(side * x, y - .3, z), .30, WHITE, 8)
        for z, a, b in ((-55, 5.4, 6.6), (-49, 7.0, 5.6)): paint.bar(v(side * a, 4.6, z), v(side * b, y - .4, z + 4.5), .14, WHITE, 6)
    for i in range(8):  # Landing lights on the edge.
        a = disc[i]
        paint.box((a[0] * .97 - .12, y, (a[1] - c[2]) * .97 + c[2] - .12), (a[0] * .97 + .12, y + .16, (a[1] - c[2]) * .97 + c[2] + .12), rgb('#ffd84a'))
    # Mast with domes, radars and a horn.
    top = 17.5
    for side in (-1, 1):
        paint.prism([(side * 2.6 - .35, -3.6), (side * 2.6 + .35, -3.6), (side * 2.6 + .35, -1.2), (side * 2.6 - .35, -1.2)], top, top + 4.3, WHITE, WHITE,
                    [(side * 1.7 - .25, -4.6), (side * 1.7 + .25, -4.6), (side * 1.7 + .25, -3.0), (side * 1.7 - .25, -3.0)])
        paint.lathe(v(side * 3.1, top, 3.0), [(.9, 0), (1.05, .5), (1.05, 1.0), (.8, 1.6), (.4, 1.95), (0, 2.05)], WHITE, 16)
    paint.box((-2.4, top + 4.1, -4.9), (2.4, top + 4.5, -2.8), WHITE, True)
    paint.lathe(v(0, top + 4.5, -3.8), [(.7, 0), (.85, .4), (.75, 1.0), (.4, 1.35), (0, 1.45)], WHITE, 14)
    paint.bar(v(0, top + 5.9, -3.8), v(0, top + 9.5, -3.8), .16, WHITE, 6)
    paint.box((-2.0, top + 7.2, -3.95), (2.0, top + 7.5, -3.65), STEEL, True)
    # Dressed overall: pennants from bow to mast to stern.
    peak = v(0, top + 9.4, -3.8)
    tints = [rgb(c) for c in ('#f7d117', '#17181b', '#e2322d', '#f6f6f2', '#1f6fc4', '#2f9a4c')]
    for a, b, n in ((v(0, 7.9, BOW - 1.0), peak, 30), (peak, v(0, 9.0, -39.6), 20)):
        for i in range(n):
            p, q = (a + (b - a) * (i + .1) / n), (a + (b - a) * (i + .9) / n)
            sag = lambda t: -2.4 * math.sin(math.pi * t) * UP
            p, q = p + sag((i + .1) / n), q + sag((i + .9) / n)
            for facing in (v(1, 0, 0), v(-1, 0, 0)): paint.triangle(p, q, (p + q) / 2 - UP * 1.15, facing, tints[i % 6])
    paint.bar(v(0, deck_y(BOW - 1), BOW - 1.0), v(0, 9.2, BOW - 1.0), .10, STEEL, 6)
    # Foredeck: pool with a yellow slide, loungers and two parasols.
    paint.prism(rounded(35.5, 47, 3.4, 4, 6, .6), 5.0, 6.35, WHITE, WHITE)
    glass.prism(rounded(36.2, 46.3, 2.8, 3.6, 6, .6), 6.2, 6.37, rgb('#38b6d8'), rgb('#38b6d8'))
    path = [v(2.2 * math.cos(t) - 1.2, 11.2 - 4.6 * t / 7.2, 34.0 + 2.2 * math.sin(t) + t * .35) for t in np.linspace(0, 7.2, 26)]
    paint.grid([[p + v(math.cos(a) * .55, math.sin(a) * .42, 0) for a in np.linspace(math.pi, TAU, 6)] for p in path], rgb('#f7d117'), lambda p: v(0, -1, .1))
    paint.grid([[p + v(math.cos(a) * .50, math.sin(a) * .38, 0) for a in np.linspace(math.pi, TAU, 6)] for p in path], rgb('#ffe14d'), lambda p: v(0, 1, -.1))
    for side in (-1, 1):
        for i in range(3):
            z = 37 + i * 3.0
            half = deck_half(z) - 1.4
            if half < 4.6: continue
            y = deck_y(z)
            paint.box((side * half - .35, y + .25, z - .9), (side * half + .35, y + .4, z + .6), rgb('#f7d117'))
            paint.quad(v(side * half - .35, y + .4, z + .6), v(side * half + .35, y + .4, z + .6), v(side * half + .35, y + .95, z + 1.2), v(side * half - .35, y + .95, z + 1.2), v(0, 1, -1), rgb('#f7d117'))
    # Tender on its davits, port and starboard.
    for side in (-1, 1):
        paint.prism([(side * 7.45 - .8, 2), (side * 7.45 + .8, 2), (side * 7.45 + .75, 6.6), (side * 7.45, 8.0), (side * 7.45 - .75, 6.6)], 8.5, 9.4, rgb('#e2622d'), rgb('#f6f6f2'), bottom=rgb('#b84a1e'))
        for z in (3.0, 6.0): paint.bar(v(side * 6.6, 11.2, z), v(side * 7.6, 9.4, z), .14, WHITE)
    write('yacht.glb', dict(Paint=paint, Glass=glass))


def yacht_banner():
    """Cloth along the hull, made of the game's own Tour d'Ambiance board."""
    board = Image.open(ASSETS / 'boarding/tour-dambiance-vierkant.png').convert('RGB')
    yellow = board.getpixel((20, 20))
    k = board.size[0] / 680.0
    crop = lambda x0, y0, x1, y1: board.crop((int(x0 * k), int(y0 * k), int(x1 * k), int(y1 * k)))
    bubble, tour, ambiance = crop(150, 48, 530, 430), crop(85, 434, 595, 552), crop(85, 552, 595, 630)
    sheet = Image.new('RGB', (4096, 384), yellow)

    def paste(piece, x, height, y):
        piece = piece.resize((round(piece.size[0] * height / piece.size[1]), height), Image.LANCZOS)
        sheet.paste(piece, (round(x), y))
        return x + piece.size[0]
    paste(bubble, 60, 340, 22)
    x = paste(tour, 640, 238, 73)
    paste(ambiance, x + 60, 190, 104)
    paste(bubble, 4096 - 60 - 340, 340, 22)
    d = ImageDraw.Draw(sheet)
    for edge in (0, 372): d.rectangle([0, edge, 4096, edge + 11], fill=(16, 16, 16))
    for i in range(33):
        for y in (22, 362): d.ellipse([i * 127 + 10, y - 6, i * 127 + 22, y + 6], fill=(90, 80, 20))
    sheet.resize((2048, 192), Image.LANCZOS).save(OUT / 'yacht_banner.png')


# --- the castle -------------------------------------------------------------------------------

STONE, QUOIN, SLATE, RIDGE = rgb('#d8c9a4'), rgb('#e8dfc6'), rgb('#46525f'), rgb('#e0b040')
PANE, FRAME = rgb('#2c3b4c'), rgb('#eee8d8')


def chateau():
    """62 m wide, front towards +z."""
    paint, glass = Mesh(), Mesh()

    def window(x, y, z, w, h, out, arched=False, balcony=False):
        """out: unit vector; the window lies on the wall at (x, z)."""
        side = np.cross(UP, out)
        o = v(x, y, z) + out * .03
        q = lambda a, b, m: o + side * a + UP * b + out * m
        hw = w / 2
        paint.quad(q(-hw - .2, -.2, 0), q(hw + .2, -.2, 0), q(hw + .2, h + .2, 0), q(-hw - .2, h + .2, 0), out, FRAME)
        glass.quad(q(-hw, 0, .03), q(hw, 0, .03), q(hw, h, .03), q(-hw, h, .03), out, PANE)
        paint.quad(q(-.05, 0, .05), q(.05, 0, .05), q(.05, h, .05), q(-.05, h, .05), out, FRAME)
        for t in (.36, .70): paint.quad(q(-hw, h * t - .04, .05), q(hw, h * t - .04, .05), q(hw, h * t + .04, .05), q(-hw, h * t + .04, .05), out, FRAME)
        if arched:
            for i in range(6):
                a, b = math.pi * i / 6, math.pi * (i + 1) / 6
                paint.triangle(q(0, h, .01), q((hw + .2) * math.cos(a), h + (hw + .2) * math.sin(a), .01), q((hw + .2) * math.cos(b), h + (hw + .2) * math.sin(b), .01), out, FRAME)
                glass.triangle(q(0, h, .035), q(hw * math.cos(a), h + hw * math.sin(a), .035), q(hw * math.cos(b), h + hw * math.sin(b), .035), out, PANE)
        if balcony:
            low = o + UP * -.35
            corners = [low - side * (hw + .7), low + side * (hw + .7)]
            paint.box(np.minimum(corners[0], corners[1] + out * 1.1).tolist(), (np.maximum(corners[0], corners[1] + out * 1.1) + UP * .22).tolist(), QUOIN, True)
            for i in range(9): paint.bar(low - side * (hw + .65) + side * (2 * hw + 1.3) * i / 8 + out * 1.0 + UP * .2, low - side * (hw + .65) + side * (2 * hw + 1.3) * i / 8 + out * 1.0 + UP * 1.1, .05, RIDGE)
            paint.bar(low - side * (hw + .65) + out + UP * 1.1, low + side * (hw + .65) + out + UP * 1.1, .08, RIDGE)

    def wing(x0, x1, z0, z1, tall, roof, inset, bays, floors, front=True):
        paint.box((x0, 0, z0), (x1, tall, z1), STONE)
        paint.box((x0 - .12, 0, z0 - .12), (x1 + .12, .9, z1 + .12), QUOIN)
        for y in [4.6 * f for f in range(1, floors)] + [tall - .1]:
            paint.box((x0 - .15, y - .15, z0 - .15), (x1 + .15, y + .20, z1 + .15), QUOIN)
        for x in (x0, x1):  # Dressed stones on the corners.
            for z in (z0, z1):
                for i in range(int(tall / .8)):
                    s = .62 if i % 2 else .42
                    paint.box((x - s, i * .8 + .05, z - s if z == z0 else z - s), (x + s, i * .8 + .72, z + s), QUOIN) if False else None
                    paint.box((min(x, x + (.07 if x == x1 else -.07)) - (s if x == x1 else 0), i * .8 + .06, min(z, z + (.07 if z == z1 else -.07)) - (s if z == z1 else 0)),
                              (max(x, x + (.07 if x == x1 else -.07)) + (s if x == x0 else 0), i * .8 + .74, max(z, z + (.07 if z == z1 else -.07)) + (s if z == z0 else 0)), QUOIN)
        # Steep hipped roof with a golden crest.
        e = .45
        a, b, c, d = v(x0 - e, tall, z0 - e), v(x1 + e, tall, z0 - e), v(x1 + e, tall, z1 + e), v(x0 - e, tall, z1 + e)
        r0, r1 = v(x0 + inset, tall + roof, (z0 + z1) / 2), v(x1 - inset, tall + roof, (z0 + z1) / 2)
        paint.quad(d, c, r1, r0, v(0, .5, 1), SLATE)
        paint.quad(a, b, r1, r0, v(0, .5, -1), SLATE)
        paint.triangle(a, d, r0, v(-1, .5, 0), SLATE)
        paint.triangle(b, c, r1, v(1, .5, 0), SLATE)
        paint.bar(r0, r1, .22, RIDGE)
        for p in (r0, r1):
            paint.bar(p, p + UP * 1.7, .12, RIDGE, 6)
            paint.lathe(p + UP * 1.6, [(0, 0), (.22, .15), (.22, .3), (0, .45)], RIDGE, 8)
        width = (x1 - x0) / bays
        for i in range(bays):
            x = x0 + (i + .5) * width
            for f in range(floors):
                if front and not (i == bays // 2 and f == 0 and bays % 2 and x1 - x0 < 16): window(x, 1.1 + 4.6 * f, z1, 1.35, 2.35, v(0, 0, 1), f == 0)
                window(x, 1.1 + 4.6 * f, z0, 1.35, 2.35, v(0, 0, -1))
            # Dormer: a little stone house in the roof.
            if front:
                slope = (z1 + e - (z0 + z1) / 2) / roof
                y = tall + .5
                z = z1 + e - .5 * slope - .2
                paint.box((x - .95, y - .4, z - 2.4), (x + .95, y + 2.1, z + .05), STONE)
                window(x, y + .15, z + .05, 1.0, 1.55, v(0, 0, 1))
                tip = v(x, y + 3.5, z + .12)
                paint.triangle(v(x - 1.15, y + 2.1, z + .12), v(x + 1.15, y + 2.1, z + .12), tip, v(0, 0, 1), QUOIN)
                for s in (-1, 1): paint.quad(v(x + s * 1.2, y + 2.05, z + .15), v(x + s * 1.2, y + 2.05, z - 3.2), tip + v(0, .05, -3.4), tip + v(0, .05, .05), v(s, 1, 0), SLATE)
    wing(-24, 24, -6.5, 6.5, 9.4, 8.2, 6.0, 9, 2)
    wing(-7.0, 7.0, -7.6, 9.2, 14.0, 9.6, 4.2, 3, 3)
    # Main door, steps and coat of arms with the golden track.
    for i in range(6): paint.prism([(-4.6 + i * .35, 9.2), (4.6 - i * .35, 9.2), (4.6 - i * .35, 13.2 - i * .55), (-4.6 + i * .35, 13.2 - i * .55)], i * .18, (i + 1) * .18, QUOIN, QUOIN)
    door = lambda a, b, m: v(a, 1.08 + b, 9.24 + m)
    paint.quad(door(-1.5, 0, 0), door(1.5, 0, 0), door(1.5, 3.4, 0), door(-1.5, 3.4, 0), v(0, 0, 1), FRAME)
    paint.quad(door(-1.15, 0, .03), door(1.15, 0, .03), door(1.15, 3.1, .03), door(-1.15, 3.1, .03), v(0, 0, 1), rgb('#1d4030'))
    for s in (-1, 1): paint.lathe(v(s * .25, 2.5, 9.32), [(0, 0), (.07, .05), (.07, .12), (0, .17)], RIDGE, 6)
    window(0, 6.0, 9.2, 1.9, 2.9, v(0, 0, 1), True, True)
    for i in range(24):
        a, b = TAU * i / 24, TAU * (i + 1) / 24
        pt = lambda t, q: v(q * 1.55 * math.cos(t), 15.9 + q * .95 * math.sin(t), 9.35)
        paint.quad(pt(a, .62), pt(a, 1), pt(b, 1), pt(b, .62), v(0, 0, 1), RIDGE)
    paint.box((-2.4, 14.0, 7.6), (2.4, 17.4, 9.3), STONE)
    paint.triangle(v(-2.7, 17.4, 9.32), v(2.7, 17.4, 9.32), v(0, 19.2, 9.32), v(0, 0, 1), QUOIN)
    for s in (-1, 1): paint.quad(v(s * 2.75, 17.35, 9.4), v(s * 2.75, 17.35, 4.8), v(0, 19.3, 4.8), v(0, 19.3, 9.4), v(s, 1, 0), SLATE)
    # Round towers with pointed hats.
    for x, z, r, tall, hat in [(-26, 5.0, 4.0, 13.6, 11.5), (26, 5.0, 4.0, 13.6, 11.5), (-26, -6.0, 3.4, 12.2, 9.5), (26, -6.0, 3.4, 12.2, 9.5)]:
        o = v(x, 0, z)
        paint.lathe(o, [(r + .15, 0), (r + .15, .9), (r, .95), (r, tall - .9), (r + .4, tall - .3), (r + .4, tall)], lambda j: QUOIN if j in (0, 1, 3, 4) else STONE, 24)
        paint.lathe(o, [(r + .75, tall - .05), (r * .60, tall + hat * .40), (r * .25, tall + hat * .76), (.05, tall + hat)], SLATE, 24)
        paint.bar(o + UP * (tall + hat - .2), o + UP * (tall + hat + 2.2), .13, RIDGE, 6)
        paint.lathe(o + UP * (tall + hat + .5), [(0, 0), (.3, .22), (.3, .4), (0, .62)], RIDGE, 8)
        for f in range(3):
            for a in (math.pi / 2, math.pi / 2 + .95 * (-1 if x > 0 else 1) * -1, math.pi / 2 + (.95 if x > 0 else -.95) * -1):
                d = v(math.cos(a), 0, math.sin(a))
                if z < 0 and d[2] > .3: continue
                p = o + d * (r + .0)
                window(p[0], 1.6 + f * 4.0, p[2], .8, 1.9, d)
    for x in (-15, -8.8, 8.8, 15):  # Chimneys.
        paint.box((x - .8, 12, -2.6), (x + .8, 20.4, -1.2), rgb('#b8705a'))
        paint.box((x - 1.0, 20.4, -2.8), (x + 1.0, 20.9, -1.0), QUOIN)
    # Forecourt: balustrade, fountain and clipped trees.
    for s in (-1, 1):
        for i in range(12): paint.box((s * (8 + i * 2.0) - .14, 0, 26 - .14), (s * (8 + i * 2.0) + .14, .85, 26.14), QUOIN)
        paint.box((min(s * 7.8, s * 30.2), .85, 25.8), (max(s * 7.8, s * 30.2), 1.05, 26.2), QUOIN)
        for x in (7.6, 30.4):
            paint.box((s * x - .5, 0, 25.5), (s * x + .5, 1.7, 26.5), QUOIN)
            paint.lathe(v(s * x, 1.7, 26), [(.2, 0), (.5, .3), (.55, .7), (.25, 1.0), (0, 1.1)], QUOIN, 10)
        for i in range(5):
            o = v(s * (10 + i * 4.6), 0, 17.5)
            paint.box((o[0] - .45, 0, 17.05), (o[0] + .45, .7, 17.95), rgb('#c9b48a'))
            paint.lathe(o + UP * .7, [(.75, 0), (.62, .8), (.40, 1.7), (.12, 2.5), (0, 2.6)], rgb('#2f5a34'), 10)
    o = v(0, 0, 19.5)
    paint.lathe(o, [(3.6, 0), (3.7, .7), (3.3, .72), (3.3, .5)], QUOIN, 28)
    glass.lathe(o, [(3.32, .52), (1.0, .54), (0, .55)], rgb('#4aa3c4'), 28)
    paint.lathe(o + UP * .4, [(.45, 0), (.3, .8), (1.5, 1.3), (1.55, 1.45), (.25, 1.4), (.2, 2.1), (.8, 2.4), (.8, 2.5), (0, 2.5)], QUOIN, 18)
    paint.quad(v(-31, .02, 9), v(31, .02, 9), v(31, .02, 27), v(-31, .02, 27), UP, rgb('#c4b48c'))
    # Flag pole on the middle roof.
    paint.bar(v(0, 23.0, .8), v(0, 31.5, .8), .16, FRAME, 6)
    write('chateau.glb', dict(Paint=paint, Glass=glass))


# --- the train --------------------------------------------------------------------------------

def train():
    """Orange express of the early eighties: a power car and one coach, coupled together in the game."""
    orange, grey, dark, belt, roof = rgb('#e4611c'), rgb('#e6e7e4'), rgb('#22262a'), rgb('#4b4f52'), rgb('#8c9296')

    def section(shrink=1.0, drop=0.0, narrow=1.0):
        """Outline from the bottom left over the roof to the bottom right."""
        half = 1.45 * narrow
        side = [(half * .93, .55), (half, .9), (half, 1.55), (half, 2.45), (half * .985, 2.75), (half * .93, 3.25), (half * .66, 3.62), (0, 3.75)]
        side = [(x, .55 + (y - .55) * shrink - drop) for x, y in side]
        return side + [(-x, y) for x, y in reversed(side[:-1])]
    tint = [belt, orange, grey, orange, orange, roof, roof]
    tint = tint + tint[::-1]

    def wheels(paint, z):
        for dz in (-1.3, 1.3):
            for x in (-.72, .72):
                rim = [v(x, .46 + .46 * math.sin(TAU * i / 14), z + dz + .46 * math.cos(TAU * i / 14)) for i in range(14)]
                for i in range(14):
                    for s in (-1, 1): paint.triangle(v(x + s * .06, .46, z + dz), rim[i] + v(s * .06, 0, 0), rim[(i + 1) % 14] + v(s * .06, 0, 0), v(s, 0, 0), rgb('#5b5f62'))
                    paint.quad(rim[i] - v(.06, 0, 0), rim[i] + v(.06, 0, 0), rim[(i + 1) % 14] + v(.06, 0, 0), rim[(i + 1) % 14] - v(.06, 0, 0), rim[i] - v(x, .46, z + dz), rgb('#7b8083'))
        paint.box((-1.05, .35, z - 2.0), (1.05, .75, z + 2.0), dark)

    def body(paint, glass, z0, z1, panes):
        out = section()
        paint.grid([[v(x, y, z) for x, y in out] for z in (z0, z1)], lambda i, j: tint[j], lambda p: v(p[0], (p[1] - 2.0) * .8, 0), smooth=False)
        paint.quad(v(-1.35, .55, z0), v(1.35, .55, z0), v(1.35, .55, z1), v(-1.35, .55, z1), -UP, dark)
        for z, f in ((z0, -1), (z1, 1)):
            for i in range(len(out) - 1): paint.triangle(v(0, 2, z), v(*out[i], z), v(*out[i + 1], z), v(0, 0, f), dark)
        for a, b in panes:
            for s in (-1, 1): glass.quad(v(s * 1.465, 1.75, a), v(s * 1.465, 1.75, b), v(s * 1.462, 2.42, b), v(s * 1.462, 2.42, a), v(s, 0, 0), dark)
    # Coach: 18.7 m.
    paint, glass = Mesh(), Mesh()
    body(paint, glass, -9.2, 9.2, [(-7.0 + i * 1.95, -5.55 + i * 1.95) for i in range(8)])
    for s in (-1, 1):
        for z in (-8.3, 8.3): paint.quad(v(s * 1.47, .75, z - .45), v(s * 1.47, .75, z + .45), v(s * 1.47, 2.65, z + .45), v(s * 1.47, 2.65, z - .45), v(s, 0, 0), grey)
    wheels(paint, -9.2)
    write('train_coach.glb', dict(Paint=paint, Glass=glass))
    # Power car with its long nose: 22 m, front at +z.
    paint, glass = Mesh(), Mesh()
    body(paint, glass, -11.0, 5.0, [])
    rows = []
    for t in np.linspace(0, 1, 12):
        shrink = 1 - .66 * max(0, (t - .08) / .92) ** 1.35
        rows.append([v(x, max(.4, y), 5.0 + 6.0 * t) for x, y in section(shrink, 0, 1 - .42 * t ** 2.4)])
    paint.grid(rows, lambda i, j: tint[j] if not (4 <= j <= 9 and 2 <= i <= 5) else dark, lambda p: v(p[0], (p[1] - 1.4) * .8, .8))
    tip = sum(rows[-1]) / len(rows[-1])
    for i in range(len(rows[-1])): paint.triangle(tip + v(0, 0, .14), rows[-1][i], rows[-1][(i + 1) % len(rows[-1])], v(0, 0, 1), orange if i < len(rows[-1]) - 1 else belt)
    for a, b in zip(rows, rows[1:]): paint.quad(a[0], a[-1], b[-1], b[0], -UP, dark)
    for s in (-1, 1):
        for z in (-8, -5.5, -3, -.5): paint.quad(v(s * 1.465, 1.7, z), v(s * 1.465, 1.7, z + 1.7), v(s * 1.465, 2.45, z + 1.7), v(s * 1.465, 2.45, z), v(s, 0, 0), belt)
        paint.box((s * .62 - .17, 1.0, 10.7), (s * .62 + .17, 1.25, 11.16), rgb('#fff6cf'))
    paint.bar(v(0, 3.7, -7.0), v(0, 4.9, -5.6), .10, belt)
    paint.bar(v(0, 4.9, -5.6), v(0, 5.55, -6.6), .08, belt)
    paint.bar(v(-.8, 5.55, -6.6), v(.8, 5.55, -6.6), .08, belt)
    wheels(paint, -7.6)
    wheels(paint, 3.4)
    write('train_power.glb', dict(Paint=paint, Glass=glass))


if __name__ == '__main__':
    yacht()
    yacht_banner()
    chateau()
    train()
