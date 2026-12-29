"""How the land lies beside every road around Villers Pratte: read by make_ardennes.py, which
runs it in the middle of make_flanders.py (after the coarse land, before the pictures).

Woods wherever nobody lives; beside the road often a slope on one side, on the other a valley
with a stream that winds along. Never a bare plain."""


def sp(road, key, turn=0):
    return [(q["from"], q["to"]) for q in roads[road]["spans"] if q["key"] == key][turn]


OPEN, LEVEL, BANK, ROCK, VALE, HEATH, MEADOW = range(7)
NEAR = [0.0, 0.0, 1.7, 2.5, -0.25, 0.1, 0.0]        # Height of the shoulder that the game draws.
START = [78.0, 21.0, 19.0, 19.0, 0.0, 44.0, 104.0]  # Where the woods begin.
lie = [np.full((2, len(r["x"])), LEVEL) for r in roads]


def scene(road, a, b, left, right):
    i, j = int(max(a, 0) / STEP), int(min(b, len(roads[road]["x"]) * STEP) / STEP)
    if left is not None: lie[road][0, i:j] = left
    if right is not None: lie[road][1, i:j] = right


# From Ghent: the stream, La Redoute with its meadow, the wooded descent, the Rosier, the old circuit.
scene(0, 0, 345, VALE, BANK); scene(0, 285, 400, None, OPEN)
a, b = sp(0, "redoute"); scene(0, 365, a + 470, LEVEL, BANK); scene(0, a + 470, b, MEADOW, BANK)
a, b = sp(0, "plateau"); scene(0, a - 40, b, LEVEL, MEADOW)
a, b = sp(0, "descent"); scene(0, a, a + 210, BANK, LEVEL); scene(0, a + 210, b, ROCK, VALE)
a, b = sp(0, "woods"); scene(0, a, b + 40, LEVEL, VALE)
a, b = sp(0, "rosier"); scene(0, a, a + 420, BANK, LEVEL); scene(0, a + 420, b, LEVEL, BANK)
a, b = sp(0, "fagnes"); scene(0, a, b, HEATH, HEATH)
a, b = sp(0, "circuit"); scene(0, a, a + 90, LEVEL, LEVEL); scene(0, a + 90, a + 330, BANK, MEADOW); scene(0, a + 330, b, BANK, VALE)
scene(0, sp(0, "town")[0], 9999, OPEN, OPEN)
# To Ghent: the town, the Stockeu, the high fens, down through the woods, the cliffs above the bend of the river.
scene(1, 0, 460, OPEN, OPEN)
a, b = sp(1, "stockeu"); scene(1, a + 150, b - 90, BANK, LEVEL); scene(1, b - 90, b + 90, MEADOW, LEVEL)
a, b = sp(1, "fagnes"); scene(1, a + 90, b, HEATH, HEATH)
a, b = sp(1, "descent"); scene(1, a, a + 220, BANK, LEVEL); scene(1, a + 220, b, BANK, VALE)
a, b = sp(1, "woods"); scene(1, a, b, LEVEL, VALE)
a, b = sp(1, "faucons"); scene(1, a - 90, b + 70, ROCK, VALE)
a, b = sp(1, "descent", 1); scene(1, a - 60, a + 60, LEVEL, LEVEL); scene(1, a + 60, a + 520, VALE, ROCK); scene(1, a + 520, b, LEVEL, BANK)
scene(1, b, 9999, OPEN, OPEN)
# The plateau in between: heather in clearings.
a, b = sp(2, "fagnes"); scene(2, a, b - 160, HEATH, HEATH)
a, b = sp(2, "fagnes", 1); scene(2, a + 90, b, HEATH, HEATH)
# The old railway: the stream on the left, the foot of the Stockeu on the right.
scene(3, 0, 70, OPEN, OPEN); scene(3, 70, 1800, VALE, BANK); scene(3, 1120, 1290, None, ROCK); scene(3, 1800, 9999, LEVEL, LEVEL)
# The river road.
scene(4, 0, 190, LEVEL, BANK); scene(4, 190, BRIDGE - 45, VALE, BANK); scene(4, 620, 900, None, ROCK); scene(4, BRIDGE - 45, BRIDGE + 45, VALE, VALE)
scene(4, BRIDGE + 45, WORKS[0], ROCK, VALE); scene(4, WORKS[0], WORKS[1], OPEN, OPEN); scene(4, WORKS[1], gate_s - 300, BANK, VALE)
scene(4, gate_s - 300, gate_s - 110, LEVEL, LEVEL); scene(4, gate_s - 110, 9999, OPEN, OPEN)
scene(5, 0, 9999, OPEN, OPEN)

# --- streams: narrow, winding, from pool to pool -----------------------------------------------------------
wild = np.random.default_rng(1980)
rivers = []


def stream(road, a, b, course, drop, flows, hidden=(True, True)):
    """course = [(station, metres to the right of the road), ...]; flows = 1 with the riders, -1 towards them."""
    r = roads[road]; n = len(r["x"])
    s = np.arange(a, b, 1.0)
    at_, off = np.array([c[0] for c in course], float), np.array([c[1] for c in course], float)
    k = np.clip(np.searchsorted(at_, s, side="right") - 1, 0, len(at_) - 2)
    t = np.clip((s - at_[k]) / (at_[k + 1] - at_[k]), 0, 1); t = t * t * (3 - 2 * t)
    away = off[k] * (1 - t) + off[k + 1] * t
    calm = np.ones_like(s)
    if road == 4: calm = smooth(25, 70, np.abs(s - BRIDGE)) * (1 - .55 * smooth(WORKS[0] + 260, WORKS[0] + 300, s) * smooth(WORKS[0] + 460, WORKS[0] + 420, s))
    f1, f2 = wild.uniform(0, 6.28, 2)
    away += np.sign(away) * calm * (7.5 * np.sin(s * 2 * np.pi / 88 + f1 + 1.3 * np.sin(s / 71)) + 3.0 * np.sin(s * 2 * np.pi / 37 + f2))
    for end, hide in ((s - a, hidden[0]), (b - s, hidden[1])):  # It comes out of the woods, and goes back in.
        if hide: away += np.sign(away) * 120 * np.clip(1 - end / 130, 0, 1) ** 2
    i = np.clip((s / STEP).astype(int), 0, n - 1); ang = r["angle"][i]
    over = s - i * STEP  # Before the first metre and after the last one: straight on.
    x = r["x"][i] + np.cos(ang) * away + np.sin(ang) * over
    z = r["z"][i] + np.sin(ang) * away - np.cos(ang) * over
    for _ in range(12):
        x[1:-1] += .25 * (x[2:] - 2 * x[1:-1] + x[:-2]); z[1:-1] += .25 * (z[2:] - 2 * z[1:-1] + z[:-2])
    want = r["y"][i] - (drop(s) if callable(drop) else drop)
    if road == 4: want = want - 2.7 * smooth(BRIDGE - 72, BRIDGE - 8, s) * smooth(BRIDGE + 72, BRIDGE + 8, s)
    if flows < 0: x, z, want, s = x[::-1], z[::-1], want[::-1], s[::-1]
    run = np.concatenate([[0], np.cumsum(np.hypot(np.diff(x), np.diff(z)))])
    m = np.arange(0, run[-1], 1.5)
    x, z, want, s = (np.interp(m, run, v) for v in (x, z, want, s))
    want = np.minimum.accumulate(gaussian_filter1d(want, 8, mode="nearest"))
    y, white, high = np.zeros_like(want), np.zeros_like(want), want[0]
    step, wait = wild.uniform(.45, .95), 0
    steep = (want[0] - want[-1]) / max(m[-1], 1)
    for q in range(len(m)):
        wait += 1
        if high - want[q] > step and wait > 3:
            high -= step; wait = 0
            for off, much in enumerate((1, 1, 1, .8, .55, .35, .2)): white[min(max(q - 1 + off, 0), len(m) - 1)] = max(much, white[min(max(q - 1 + off, 0), len(m) - 1)])
            step = wild.uniform(.45, .95) if steep < .02 else wild.uniform(.5, 1.25)
        elif steep > .03: high -= .012
        y[q] = high
    wide = 3.1 + 1.0 * np.sin(m / 23.0 + f1) + .5 * np.sin(m / 9.0)
    if road == 4: wide += .8
    rivers.append(dict(x=x, z=z, y=y, white=white, wide=wide, road=road, s=s))
    print("stream along %d: %.0f m, falls %.1f m in %d steps" % (road, m[-1], y[0] - y[-1], (np.diff(white) > 0).sum()))


a, b = sp(0, "descent"); c = sp(0, "woods")
stream(0, -60, 430, [(-60, -34), (430, -34)], 2.6, -1)
stream(0, a + 160, c[1] + 60, [(0, 36), (9999, 36)], lambda s: 4.2 + 2.5 * smooth(c[0] + 60, a + 420, s), 1)
a, b = sp(0, "circuit")
stream(0, a + 300, b + 40, [(0, 42), (9999, 36)], 6.0, 1)
a, b = sp(1, "descent"); d = b
stream(1, a + 190, sp(1, "woods")[1] - 60, [(0, 40), (9999, 34)], lambda s: 4.0 + 3.0 * smooth(d, d - 250, s), 1)
a, b = sp(1, "faucons")
low = float(ROAD_BACK["y"][int(a / STEP)]) - 5.0
stream(1, a - 130, b + 190, [(0, 36), (a - 60, 36), (a + 150, 66), (a + 330, 92), (9999, 80)], lambda s: np.interp(s, np.arange(len(ROAD_BACK["y"])) * STEP, ROAD_BACK["y"]) - low + .004 * (s - a), 1)
a, b = sp(1, "descent", 1)
stream(1, a - 20, a + 620, [(0, -40), (9999, -36)], 5.5, 1)
stream(3, 70, 1840, [(0, -33), (9999, -33)], 3.0, -1)
stream(4, 170, gate_s - 180, [(0, -32), (BRIDGE - 34, -31), (BRIDGE + 34, 31), (WORKS[0], 33), (WORKS[0] + 200, 52), (WORKS[0] + 270, 43), (WORKS[0] + 450, 43), (WORKS[0] + 540, 60), (WORKS[1], 40), (9999, 33)], 3.0, 1)
rx, rz, ry = (np.concatenate([r[k] for r in rivers]) for k in ("x", "z", "y"))
rtree = cKDTree(np.c_[rx, rz])
flow, rwho = rtree.query(np.c_[gx.ravel(), gz.ravel()])
flow, rwho = flow.reshape(gx.shape), rwho.reshape(gx.shape)

# --- slopes ------------------------------------------------------------------------------------------------
hills = noise(420, 3) * 14.0 + noise(150, 4) * 5.0
rough, bumps = noise(46, 21), noise(90, 22)
base = land + hills * smooth(60, 330, near) + 30.0 * smooth(150, 420, near)
total, weight = base * (1 / 185.0) ** 5, np.full_like(base, (1 / 185.0) ** 5)
begin, mostly = np.zeros_like(base), np.zeros_like(base)
lips = np.full_like(base, 1e9)
blur = lambda v: gaussian_filter1d(v.astype(float), 18 / STEP, mode="nearest", axis=-1)
for index, r in enumerate(roads):
    dr, ir = cKDTree(np.c_[r["x"], r["z"]]).query(np.c_[gx.ravel(), gz.ravel()], distance_upper_bound=700)
    dr, ir = np.minimum(dr, 700).reshape(gx.shape), np.minimum(ir, len(r["x"]) - 1).reshape(gx.shape)
    ang = r["angle"][ir]
    to_right = ((gx - r["x"][ir]) * np.cos(ang) + (gz - r["z"][ir]) * np.sin(ang)) >= 0
    y = r["y"][ir]
    share = [blur(lie[index] == k) for k in range(7)]
    here = [np.where(to_right, w[1][ir], w[0][ir]) for w in share]
    shoulder = np.concatenate([np.full(int((q["to"] - q["from"]) / STEP), float(q["bank"])) for q in r["spans"]])
    shoulder = np.concatenate([shoulder, np.zeros(len(r["x"]))])[:len(r["x"])]
    shoulder = np.maximum(sum(share[k] * NEAR[k] for k in range(7)), np.where(share[VALE] > .5, -9, shoulder))
    r["left"], r["right"] = gaussian_filter1d(shoulder[0], 12), gaussian_filter1d(shoulder[1], 12)
    lip = np.where(to_right, r["right"][ir], r["left"][ir])
    yr = ry[rwho]
    beyond = yr + .9 + 27 * smooth(12, 125, flow) + 2.0 * rough * smooth(14, 60, flow)
    # Which side of the water? Whoever is nearer to the road than the stream is, is on this side.
    span_ = np.hypot(rx[rwho] - r["x"][ir], rz[rwho] - r["z"][ir])
    down = y - .6 + (yr + .7 - y + .6) * smooth(9, np.maximum(span_ - 12, 20), dr)
    ground_ = [y - .5, y - .5 + 4.0 * smooth(16, 80, dr) + 1.3 * rough * smooth(15, 45, dr),
               y + 1.2 + 15 * smooth(9, 66, dr) + 2.0 * rough * smooth(15, 50, dr), y + 2.0 + 21 * smooth(8, 46, dr) + 2.6 * rough * smooth(15, 50, dr),
               np.where(dr < span_, down, beyond), y - .5 + 1.0 * rough * smooth(14, 50, dr) + 3 * smooth(40, 110, dr), y - .7 + 1.0 * bumps * smooth(18, 80, dr)]
    w = (1 / (dr + 1)) ** 5 * (dr < 600)
    total += sum(h * g for h, g in zip(here, ground_)) * w; weight += w
    first = [np.full_like(dr, q) for q in START]; first[VALE] = np.minimum(span_, 60) + 13
    if index == 4: first[OPEN] = np.where((ir * STEP > WORKS[0] - 20) & (ir * STEP < WORKS[1] + 20), 60.0, START[OPEN])
    begin += sum(h * q for h, q in zip(here, first)) * w; mostly += w
    lips = np.where(dr < 17, np.minimum(lips, y + lip * smooth(8, 13, dr) - .55 - .35 * (1 - smooth(12, 17, dr))), lips)
land = np.minimum(total / weight, lips)
begin = begin / np.maximum(mostly, 1e-30)
bed = smooth(17, 11, flow)
land = land * (1 - bed) + np.minimum(land, ry[rwho] - 1.1) * bed
# What make_flanders.py asks for later on; here there is no canal.
canal, mx, mz, ma, water_y = {"from": 0.0, "to": 0.0}, 0.0, 0.0, 0.0, 0.0
river, bed = np.zeros_like(land), flow < 13
