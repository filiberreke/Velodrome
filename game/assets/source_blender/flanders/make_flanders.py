"""Bakes the road from Roubaix to Ghent and back for the easter egg of free training.

    python3 make_flanders.py <folder>

Writes terrain.glb (landscape and woods in tiles), land.jpg (fields seen from above) and
flanders.json (roads, heights, places). pack_flanders.gd turns the last one into flanders.res.
Axes as in the game: x east, z south, y up, metres. Needs numpy, scipy and opencv.
"""
import json, struct, sys
import numpy as np, cv2
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter, gaussian_filter1d

OUT = sys.argv[1]
STEP = 0.5
GRID = 10.0
rng = np.random.default_rng(1913)  # first Tour of Flanders

# --- the roads: [length, grade %] per section and straights ("s") and bends ("a", radius, degrees) --------
# key, half width, extra rolling resistance, height of the banks beside the road, [[metres, grade], ...]
ROAD_OUT = dict(start=(0.0, 0.0), heading=0.0, base=8.0, sections=[
    ("tunnel", 3.4, 0, 0, [[45, 0]]),
    ("border", 3.6, 0, 0, [[205, 0]]),
    ("fields", 3.2, 0, 0.3, [[110, 1.2], [110, -1.2], [110, 0.4]]),
    ("foot", 3.2, 0, 0, [[120, 1.0]]),
    ("kwaremont", 2.5, .008, 0.6, [[100, 4], [120, 7.5], [100, 11], [120, 6], [110, 3.5], [150, 2.5]]),
    ("plateau", 3.0, 0, 0, [[150, 0.5]]),
    ("descent", 3.2, 0, 0.4, [[350, -8.5]]),
    ("foot", 3.0, 0, 0, [[80, 0]]),
    ("paterberg", 2.2, .009, 0.9, [[40, 6], [60, 10], [60, 14], [60, 17], [50, 20], [40, 15], [50, 7]]),
    ("plateau", 3.0, 0, 0, [[90, 0.5]]),
    ("descent", 3.2, 0, 0.4, [[520, -9.4]]),
    ("foot", 3.0, 0, 0, [[230, 0]]),
    ("koppenberg", 2.0, .011, 2.6, [[100, 5], [90, 9], [70, 14], [60, 20], [50, 22], [70, 15], [80, 9], [80, 5]]),
    ("plateau", 3.0, 0, 0, [[120, 1.0]]),
    ("descent", 3.2, 0, 0.4, [[800, -8.5]]),
    ("fields", 3.4, 0, 0, [[330, 0]]),
    ("bridge", 4.2, 0, 0, [[40, 4], [30, 0], [40, -4]]),
    ("city", 4.0, 0, 0, [[520, 0]]),
    ("plaza", 3.6, 0, 0, [[120, 0]]),
    ("tunnel", 3.0, 0, 0, [[60, 0]])],
    plan=[250, (150, 35), 120, (200, -25), 151.1,
          110, (120, -40), 90, (90, 55), 140, (160, -30), 106,
          60, (70, 60), 16.7, 90, (140, -45), 150, 10, (28, 100), 21.1,
          200, (260, 12), 105.5, 20, (60, -60), 7.2,
          120, (150, -50), 130, (160, 30), 55.3, 60, (45, -75), 111.1,
          120, (110, 35), 130, (80, -30), 110, (100, 40), 61.1,
          60, (80, 40), 4.1, 160, (180, 40), 180, (170, -45), 200.8,
          120, (120, 30), 147.2, 110, 110, (30, -70), 150, (32, 75), 181.4,
          40, (30, -60), 48.6, 60])
ROAD_BACK = dict(sections=[
    ("tunnel", 3.0, 0, 0, [[60, 0]]),
    ("plaza", 3.6, 0, 0, [[110, 0]]),
    ("city", 4.0, 0, 0, [[380, 0]]),
    ("canal", 2.8, 0, 0, [[520, 0]]),
    ("fields", 3.2, 0, 0, [[69, 0], [26, 4.5]]),
    ("drawbridge", 3.2, 0, 0, [[40, 0]]),
    ("fields", 3.2, 0, 0.3, [[26, -4.5], [169, 0]]),
    ("foot", 3.0, 0, 0, [[60, 2]]),
    ("nokere", 2.7, .007, 0.3, [[60, 4], [90, 6], [80, 7], [70, 6], [50, 5]]),
    ("plateau", 3.0, 0, 0, [[160, 0.3]]),
    ("descent", 3.2, 0, 0.4, [[300, -6]]),
    ("foot", 3.0, 0, 0, [[240, 0]]),
    ("tiegem", 3.0, 0, 1.6, [[100, 4], [120, 6], [90, 9], [130, 6.5], [120, 4]]),
    ("plateau", 3.0, 0, 0, [[110, 0.4]]),
    ("descent", 3.2, 0, 0.4, [[480, -6.8]]),
    ("fields", 3.2, 0, 0, [[300, 0]]),
    ("border", 3.6, 0, 0, [[200, 0]]),
    ("tunnel", 3.4, 0, 0, [[50, 0]])],
    plan=[60, 60, (40, -50), 15.1, 120, (30, 40), 110, (40, -45), 97.7,
          170, (250, 25), 241, (60, -60), 100, (150, 40), 62.5, 60,
          90, (120, -35), 90, (100, 30), 44.3, 50, (80, 45), 47.2,
          70, (150, -50), 99.1, 60, (90, 60), 85.8,
          120, (100, -50), 100, (90, 60), 158.5, 40, (60, -40), 28.1,
          110, (170, 45), 236.5, 80, (120, -40), 136.2, 200, 50])
TIMED = ["kwaremont", "paterberg", "koppenberg", "nokere", "tiegem"]


def walk(road):
    """Even points every STEP metres, from curvature: bends start and end gently."""
    bends = []
    for item in road["plan"]:
        if isinstance(item, tuple):
            r, deg = item
            bends.append(np.full(int(round(abs(np.radians(deg)) * r * 100)), np.radians(deg) / (abs(np.radians(deg)) * r)))
        else:
            bends.append(np.zeros(int(round(item * 100))))
    fine = np.concatenate(bends)
    length = sum(m for s in road["sections"] for m, _ in s[4])
    fine = np.resize(np.concatenate([fine, np.zeros(200)]), int(length * 100))
    fine = gaussian_filter1d(fine, 450)
    angle = np.radians(road["heading"]) + np.cumsum(fine) * 0.01
    x = road["start"][0] + np.cumsum(np.sin(angle)) * 0.01
    z = road["start"][1] - np.cumsum(np.cos(angle)) * 0.01
    pick = np.arange(0, len(x), int(STEP * 100))
    grade = np.concatenate([np.full(int(m / STEP), g) for s in road["sections"] for m, g in s[4]])[:len(pick)]
    grade = gaussian_filter1d(grade.astype(float), 9 / STEP, mode="nearest")
    y = road["base"] + np.concatenate([[0], np.cumsum(grade[:-1] * STEP / 100)])
    road.update(x=x[pick], z=z[pick], y=y, bend=fine[pick], angle=angle[pick], grade=grade)
    s, spans = 0.0, []
    for key, half, crr, bank, parts in road["sections"]:
        n = sum(m for m, _ in parts)
        spans.append(dict(key=key, **{"from": s, "to": s + n}, half=half, crr=crr, bank=bank, steep=max(g for _, g in parts), grade=sum(m * g for m, g in parts) / n))
        s += n
    road["spans"] = spans
    # Safe speed: what the bend allows, reached with a normal pull at the brakes.
    limit = np.minimum(np.sqrt(7.5 / np.maximum(np.abs(road["bend"]), 1e-4)), 40.0)
    for i in range(len(limit) - 2, -1, -1):
        limit[i] = min(limit[i], np.sqrt(limit[i + 1] ** 2 + 2 * 3.5 * STEP))
    road["limit"] = limit


walk(ROAD_OUT)
end = np.array([ROAD_OUT["x"][-1], ROAD_OUT["z"][-1]])
a = ROAD_OUT["angle"][-1]
right = np.array([np.cos(a), np.sin(a)])
ROAD_BACK.update(start=tuple(end + right * 17.0), heading=np.degrees(a) + 180.0, base=float(ROAD_OUT["y"][-1]))
walk(ROAD_BACK)
roads = [ROAD_OUT, ROAD_BACK]

# --- the canal: out of a wood, past the back of the city, beside the towpath, under the drawbridge and away -------
CANAL_HALF = 15.0  # to the edge of the water
back = {s["key"]: s for s in ROAD_BACK["spans"]}


def beside(s, points):
    """[ahead, left] of a station on the road back, on the map."""
    i = int(s / STEP)
    c, n = np.cos(ROAD_BACK["angle"][i]), np.sin(ROAD_BACK["angle"][i])
    p = np.array(points, float)
    return np.c_[ROAD_BACK["x"][i] + p[:, 0] * n - p[:, 1] * c, ROAD_BACK["z"][i] - p[:, 0] * c - p[:, 1] * n]


first, last = back["canal"]["from"], back["canal"]["to"]
course = np.concatenate([
    beside(first, [[-110, 520], [-125, 430], [-128, 340], [-120, 250], [-98, 165], [-55, 90], [0, 43]]),
    np.concatenate([beside(s, [[0, 21.0 if s > first + 60 else 24.5]]) for s in np.arange(first + 50, last - 165, 45)]),
    beside(last, [[-140, 21], [-95, 29], [-48, 45], [0, 64], [42, 77], [77, 76], [118, 66], [185, 37], [265, 0], [350, -42], [440, -78], [530, -112], [615, -158], [690, -222], [745, -300], [770, -385]])])
t = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(course, axis=0).T))])
fairway = gaussian_filter1d(np.c_[[np.interp(np.arange(0, t[-1], 1.0), t, course[:, k]) for k in (0, 1)]].T, 26, axis=0, mode="nearest")  # a point every metre
canal_line = fairway[20:-20:5]
turn = np.unwrap(np.arctan2(*np.diff(fairway[20:-20], axis=0).T))
print("canal %.0f m, tightest bend %.0f m" % (len(canal_line) * 5, 1 / np.abs(np.diff(turn)).max()))
canal_tree = cKDTree(fairway[20:-20])
open_water = cKDTree(fairway[130:-130])  # both ends lie hidden in a wood
canal_y = float(ROAD_BACK["y"][int((first + 100) / STEP)]) - 1.1
for name, r in zip(("out", "back"), roads):
    print(name, "%.0f m" % (len(r["x"]) * STEP), "climb %.0f m" % np.clip(np.diff(r["y"]), 0, None).sum(), "height %.1f..%.1f" % (r["y"].min(), r["y"].max()), "x %.0f..%.0f z %.0f..%.0f" % (r["x"].min(), r["x"].max(), r["z"].min(), r["z"].max()))

# --- the land ---------------------------------------------------------------------------------------------
px = np.concatenate([r["x"] for r in roads]); pz = np.concatenate([r["z"] for r in roads]); py = np.concatenate([r["y"] for r in roads])
prow = np.concatenate([np.full(len(r["x"]), i) for i, r in enumerate(roads)]); ps = np.concatenate([np.arange(len(r["x"])) for r in roads])
half = np.concatenate([np.concatenate([np.full(int((s["to"] - s["from"]) / STEP), s["half"]) for s in r["spans"]])[:len(r["x"])] for r in roads])
bank = np.concatenate([gaussian_filter1d(np.concatenate([np.full(int((s["to"] - s["from"]) / STEP), float(s["bank"])) for s in r["spans"]])[:len(r["x"])], 12) for r in roads])
key = np.concatenate([np.concatenate([np.full(int((s["to"] - s["from"]) / STEP), i * 100 + k) for k, s in enumerate(r["spans"])])[:len(r["x"])] for i, r in enumerate(roads)])
REACH = 620.0
x0, z0 = np.floor((px.min() - REACH) / 100) * 100, np.floor((pz.min() - REACH) / 100) * 100
nx, nz = int(np.ceil((px.max() + REACH - x0) / 200) * 200 / GRID) + 1, int(np.ceil((pz.max() + REACH - z0) / 200) * 200 / GRID) + 1
gx, gz = np.meshgrid(x0 + np.arange(nx) * GRID, z0 + np.arange(nz) * GRID)
tree = cKDTree(np.c_[px, pz])


def noise(cells, seed):
    r = np.random.default_rng(seed)
    n = r.normal(size=(int(nz * GRID / cells) + 4, int(nx * GRID / cells) + 4)).astype(np.float32)
    big = cv2.resize(n, None, fx=cells / GRID, fy=cells / GRID, interpolation=cv2.INTER_CUBIC)
    return big[:nz, :nx]


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


coarse = slice(None, None, 30)
cx, cz, cy = px[coarse], pz[coarse], py[coarse]
land = np.zeros_like(gx)
for i in range(nz):
    d2 = (gx[i][:, None] - cx) ** 2 + (gz[i][:, None] - cz) ** 2
    w = 1.0 / (d2 + 35.0 ** 2) ** 1.7
    land[i] = (w * cy).sum(1) / w.sum(1)
near, who = tree.query(np.c_[gx.ravel(), gz.ravel()])
near, who = near.reshape(gx.shape), who.reshape(gx.shape)
hills = noise(260, 3) * 6.5 + noise(110, 4) * 2.0
land = land + hills * smooth(25, 260, near) + 10.0 * smooth(300, 620, near)


def side(xs, zs, idx):
    """Metres to the right (+) or left (-) of the road."""
    r = np.concatenate([q["angle"] for q in roads])[idx]
    return (xs - px[idx]) * np.cos(r) + (zs - pz[idx]) * np.sin(r)


def shape(xs, zs, ground, d, idx):
    """Ground with the roads laid into it; the strip beside the road itself is drawn by the game."""
    lip = py[idx] + bank[idx] * smooth(12, 17, d) - 0.55 - 0.35 * (1 - smooth(12, 17, d))
    out = ground * smooth(17, 62, d) + lip * (1 - smooth(17, 62, d))
    return out


# Low banks along the canal, also where it leaves the road.
to_canal = canal_tree.query(np.c_[gx.ravel(), gz.ravel()])[0].reshape(gx.shape)
land = land * smooth(22, 110, to_canal) + (canal_y + 0.75) * (1 - smooth(22, 110, to_canal))
land = shape(gx, gz, land, near, who)
# The canal beside the towpath and the river under the bridge.
span = {(i, s["key"]): s for i, r in enumerate(roads) for s in r["spans"]}
bridge = span[(0, "bridge")]
dry = smooth(CANAL_HALF + 0.5, CANAL_HALF + 8.0, to_canal)  # the game draws the banks themselves, see _water in flanders_world.gd
bed = to_canal < CANAL_HALF + 7
land = land * dry + (canal_y - 2.5) * (1 - dry)
mid = int((bridge["from"] + bridge["to"]) / 2 / STEP)
mx, mz, ma, my = (ROAD_OUT[k][mid] for k in ("x", "z", "angle", "y"))
along = (gx - mx) * np.sin(ma) - (gz - mz) * np.cos(ma)
away = np.abs((gx - mx) * np.cos(ma) + (gz - mz) * np.sin(ma))
water_y = float(ROAD_OUT["y"][int(bridge["from"] / STEP)] - 1.4)
flow = np.abs(along + 14 * np.sin(away / 90.0) * smooth(20, 120, away))
river = smooth(24, 13, flow) * smooth(560, 420, away)
land = land * (1 - river) + (water_y - 2.6) * river
print("grid", nx, nz, "land %.1f..%.1f" % (land.min(), land.max()))

# --- fields seen from above, 2 m per pixel ----------------------------------------------------------------------
PX = 2.0
W, H = int((nx - 1) * GRID / PX), int((nz - 1) * GRID / PX)
ground = np.zeros((H, W, 3), np.uint8)
kinds = [((108, 138, 58), 7), ((92, 124, 50), 7), ((124, 148, 66), 5), ((74, 106, 44), 4), ((134, 112, 78), 4), ((118, 96, 68), 3), ((170, 158, 92), 2), ((196, 186, 50), 1.6), ((150, 142, 98), 1.6)]
odds = np.array([k[1] for k in kinds]); odds = odds / odds.sum()
borders = []
woods = np.zeros((H, W), np.uint8)


def split(quad, depth):
    a, b, c, d = quad
    u, v = np.linalg.norm(b - a) + np.linalg.norm(c - d), np.linalg.norm(d - a) + np.linalg.norm(c - b)
    size = u * v / 4 * PX * PX
    if depth > 11 or size < 9000 or (size < 42000 and rng.random() < 0.42):
        k = rng.choice(len(kinds), p=odds)
        poly = np.array([a, b, c, d])
        cv2.fillPoly(ground, [np.round(poly * 8).astype(np.int32)], tuple(int(t * rng.uniform(.92, 1.07)) for t in kinds[k][0]), cv2.LINE_AA, 3)
        middle = poly.mean(0) * PX + [x0, z0]
        far = tree.query(middle)[0]
        if rng.random() < 0.13 and far > 120: cv2.fillPoly(woods, [np.round(poly * 8).astype(np.int32)], 255, cv2.LINE_AA, 3)
        else:
            direction = (b - a) if u > v else (d - a)
            if k >= 4 or rng.random() < .35: stripes.append((poly, direction / np.linalg.norm(direction), rng.uniform(3, 6), 0.06 if k < 4 else 0.12))
            for p, q in ((a, b), (b, c)):
                if rng.random() < 0.36: borders.append((p, q))
        return
    t, w = rng.uniform(.36, .64), rng.uniform(-.05, .05)
    if u > v: p, q = a + (b - a) * t, d + (c - d) * (t + w); split((a, p, q, d), depth + 1); split((p, b, c, q), depth + 1)
    else: p, q = a + (d - a) * t, b + (c - b) * (t + w); split((a, b, q, p), depth + 1); split((p, q, c, d), depth + 1)


stripes = []
turn = np.radians(21); R = np.array([[np.cos(turn), -np.sin(turn)], [np.sin(turn), np.cos(turn)]])
mid2 = np.array([W / 2, H / 2]); reach = (W + H) * .62
split([mid2 + R @ (np.array(c) * reach) for c in ((-1, -1), (1, -1), (1, 1), (-1, 1))], 0)
for end in (fairway[150], fairway[-150]):
    outline = [end + r * np.array([np.cos(q), np.sin(q)]) for q, r in zip(np.arange(9) * 2 * np.pi / 9, (235, 205, 250, 215, 240, 210, 245, 220, 200))]
    cv2.fillPoly(woods, [np.round((np.array(outline) - [x0, z0]) / PX * 8).astype(np.int32)], 255, cv2.LINE_AA, 3)
shade = np.ones((H, W), np.float32)
for poly, d, gap, depth in stripes:
    lo, hi = np.maximum(np.floor(poly.min(0)).astype(int), 0), np.minimum(np.ceil(poly.max(0)).astype(int), [W, H])
    if (hi - lo).min() <= 0: continue
    m = np.zeros((hi[1] - lo[1], hi[0] - lo[0]), np.uint8)
    cv2.fillPoly(m, [np.round((poly - lo)).astype(np.int32)], 1)
    xs, ys = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
    wave = np.sin((xs * d[1] - ys * d[0]) * 2 * np.pi / gap)
    shade[lo[1]:hi[1], lo[0]:hi[0]] *= np.where(m > 0, 1 + depth * wave, 1).astype(np.float32)
for p, q in borders: cv2.line(ground, tuple(int(t) for t in p), tuple(int(t) for t in q), (58, 78, 36), 2, cv2.LINE_AA)
pxs, pzs = np.meshgrid(x0 + (np.arange(W) + .5) * PX, z0 + (np.arange(H) + .5) * PX)
d, idx = tree.query(np.c_[pxs.ravel(), pzs.ravel()], distance_upper_bound=60); d = np.minimum(d, 60).reshape(H, W)
speck = cv2.resize(rng.normal(size=(H // 3, W // 3)).astype(np.float32), (W, H), interpolation=cv2.INTER_LINEAR) * .05 + cv2.resize(rng.normal(size=(H // 40, W // 40)).astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC) * .05
image = ground.astype(np.float32) * (shade * (1 + speck))[..., None]
grass = np.array([96, 126, 52], np.float32) * (1 + speck)[..., None]
k = smooth(16, 24, d)[..., None]
image = image * k + grass * (1 - k)
wood = cv2.GaussianBlur(woods, (0, 0), 2.0).astype(np.float32)[..., None] / 255
wood *= smooth(70, 90, np.where(d < 60, d, 99))[..., None]
image = image * (1 - wood) + np.array([52, 72, 34], np.float32) * (1 + 2 * speck)[..., None] * wood
k = smooth(26, 36, open_water.query(np.c_[pxs.ravel(), pzs.ravel()], distance_upper_bound=60)[0]).reshape(H, W)[..., None]
image = image * k + grass * (1 + 0.6 * speck)[..., None] * (1 - k)  # grass on the banks, no field runs into the water
cv2.imwrite(OUT + "/land.jpg", np.clip(image, 0, 255).astype(np.uint8)[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 88])
print("land.jpg", W, H)

# --- woods as a bumpy green roof -----------------------------------------------------------------------------------
mask = cv2.resize(wood[..., 0], (nx, nz), interpolation=cv2.INTER_AREA) > .5
mask &= (near > 85) & (open_water.query(np.c_[gx.ravel(), gz.ravel()])[0].reshape(gx.shape) > 38)
inner = cv2.erode(mask.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
canopy = np.where(inner, land + 11 + noise(20, 9) * 2.0 + noise(10, 11) * 1.3, land - 0.5)


def normals(h):
    dx, dz = np.gradient(h, GRID, axis=1), np.gradient(h, GRID, axis=0)
    n = np.dstack([-dx, np.ones_like(h), -dz])
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def tiles(h, keep, name, size=40):
    n, found = normals(h), []
    for j in range(0, nz - 1, size):
        for i in range(0, nx - 1, size):
            sj, si = slice(j, min(j + size, nz - 1) + 1), slice(i, min(i + size, nx - 1) + 1)
            cell = keep[sj, si]
            quads = cell[:-1, :-1] | cell[1:, :-1] | cell[:-1, 1:] | cell[1:, 1:]
            if not quads.any(): continue
            rows, cols = cell.shape
            v = np.dstack([gx[sj, si], h[sj, si], gz[sj, si]]).reshape(-1, 3)
            uv = np.dstack([(gx[sj, si] - x0) / (W * PX), (gz[sj, si] - z0) / (H * PX)]).reshape(-1, 2)
            at = np.arange(rows * cols).reshape(rows, cols)
            a, b, c, e = at[:-1, :-1][quads], at[:-1, 1:][quads], at[1:, 1:][quads], at[1:, :-1][quads]
            faces = np.concatenate([np.c_[a, c, b], np.c_[a, e, c]])
            used, faces = np.unique(faces, return_inverse=True)
            middle = np.array([gx[sj, si].mean(), 0, gz[sj, si].mean()])
            found.append((name + "_%d_%d" % (i // size, j // size), v[used] - middle, n[sj, si].reshape(-1, 3)[used], uv[used], faces.reshape(-1), middle))
    return found


def glb(path, meshes):
    blob, views, access, mesh, nodes = bytearray(), [], [], [], []
    def put(data, kind, target, comp, extra=None):
        while len(blob) % 4: blob.append(0)
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=data.nbytes, target=target))
        blob.extend(data.tobytes())
        access.append(dict(bufferView=len(views) - 1, componentType=comp, count=len(data), type=kind, **(extra or {})))
        return len(access) - 1
    for name, v, n, uv, f, middle in meshes:
        v = v.astype(np.float32)
        at = dict(POSITION=put(v, "VEC3", 34962, 5126, dict(min=v.min(0).tolist(), max=v.max(0).tolist())), NORMAL=put(n.astype(np.float32), "VEC3", 34962, 5126), TEXCOORD_0=put(uv.astype(np.float32), "VEC2", 34962, 5126))
        mesh.append(dict(name=name, primitives=[dict(attributes=at, indices=put(f.astype(np.uint16), "SCALAR", 34963, 5123))]))
        nodes.append(dict(name=name, mesh=len(mesh) - 1, translation=[float(t) for t in middle]))
    while len(blob) % 4: blob.append(0)
    head = json.dumps(dict(asset=dict(version="2.0"), scene=0, scenes=[dict(nodes=list(range(len(nodes))))], nodes=nodes, meshes=mesh, accessors=access, bufferViews=views, buffers=[dict(byteLength=len(blob))])).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(blob)))
        f.write(struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


mesh = tiles(land, near < REACH, "land") + tiles(canopy, inner, "wood")
glb(OUT + "/terrain.glb", mesh)
print(len(mesh), "tiles", sum(len(m[4]) for m in mesh) // 3, "triangles")

# --- lone trees and hedges along the edges of the fields ---------------------------------------------------------------
edge = []
for p, q in borders:
    n = int(np.linalg.norm(q - p) * PX / 9)
    if n < 2: continue
    kind = rng.choice(3, p=[.45, .3, .25])
    for t in np.linspace(0, 1, n):
        w = (p + (q - p) * t) * PX + [x0, z0] + rng.normal(size=2) * 1.0
        edge.append((w[0], w[1], kind))
edge = np.array(edge)
far, who2 = tree.query(edge[:, :2])
stay = (far > 22) & (far < 260)
edge, who2 = edge[stay], who2[stay]
i, j = ((edge[:, 0] - x0) / GRID).astype(int), ((edge[:, 1] - z0) / GRID).astype(int)
stay = (~mask[j, i]) & (river[j, i] < .02) & (~bed[j, i])
edge, who2 = edge[stay], who2[stay]
print(len(edge), "trees in the fields")

data = dict(x0=x0, z0=z0, nx=nx, nz=nz, grid=GRID, land=np.round(land, 2).ravel().tolist(), size=[W * PX, H * PX], water_y=water_y, bridge=[float(mx), float(mz), float(ma)],
            canal=np.round(canal_line, 2).ravel().tolist(), canal_y=round(canal_y, 3), trees=np.round(edge, 1).ravel().tolist(), tree_road=prow[who2].tolist(), tree_s=np.round(ps[who2] * STEP).tolist(), roads=[])
for r in roads:
    data["roads"].append(dict(x=np.round(r["x"], 3).tolist(), z=np.round(r["z"], 3).tolist(), y=np.round(r["y"], 3).tolist(), limit=np.round(r["limit"], 2).tolist(), sections=r["spans"]))
data["timed"] = TIMED
json.dump(data, open(OUT + "/flanders.json", "w"))

if len(sys.argv) > 2:  # a map to look at
    view = cv2.resize(np.clip(image, 0, 255).astype(np.uint8)[..., ::-1], None, fx=.5, fy=.5, interpolation=cv2.INTER_AREA)
    lit = cv2.resize((normals(land) @ np.array([-.5, .7, -.5]) / .995).astype(np.float32), (view.shape[1], view.shape[0]))
    view = np.clip(view * np.clip(lit, .3, 1.4)[..., None], 0, 255).astype(np.uint8)
    cv2.polylines(view, [np.round((canal_line - [x0, z0]) / PX / 2 * 8).astype(np.int32)], False, (200, 150, 60), 7, cv2.LINE_AA, 3)
    for r in roads:
        pts = np.round(np.c_[r["x"] - x0, r["z"] - z0] / PX / 2 * 8).astype(np.int32)
        for s in r["spans"]:
            c = (40, 220, 205) if s["key"] in TIMED else (255, 255, 255)
            cv2.polylines(view, [pts[int(s["from"] / STEP):int(s["to"] / STEP) + 1]], False, c, 3, cv2.LINE_AA, 3)
    cv2.imwrite(sys.argv[2], view)
