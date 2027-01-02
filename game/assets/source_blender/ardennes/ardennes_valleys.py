"""How the land lies beside every road around Villers Pratte: read by make_ardennes.py, which
runs it in the middle of make_flanders.py (after the coarse land, before the pictures).

Woods wherever nobody lives; beside the road often a slope on one side, on the other a valley
with a stream that winds along. Never a bare plain."""


def sp(road, key, turn=0):
    return [(q["from"], q["to"]) for q in roads[road]["spans"] if q["key"] == key][turn]


OPEN, LEVEL, BANK, ROCK, VALE, HEATH, MEADOW, SLOPE, SHADE = range(9)  # SLOPE: a meadow uphill; SHADE: thin woods down to the water.
NEAR = [0.0, 0.0, 1.7, 2.5, -0.25, 0.1, 0.0, 0.5, -0.15]        # Height of the shoulder that the game draws.
START = [78.0, 21.0, 19.0, 19.0, 0.0, 44.0, 104.0, 46.0, 0.0]  # Where the woods begin.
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
scene(5, 0, 9999, OPEN, OPEN)

# --- streams: narrow, winding, from pool to pool -----------------------------------------------------------
wild = np.random.default_rng(1980)
rivers = []
WINDS = {FALLS_U: 9.0, CAVE_U: 9.0}  # Here the river swings aside, so that the rock behind it looks at whoever comes along.


def stream(road, a, b, course, drop, flows, hidden=(True, True)):
    """course = [(station, metres to the right of the road), ...]; flows = 1 with the riders, -1 towards them.
    Beside the river road the stations are those of the smooth line."""
    r = roads[road] if road != 4 else VALLEY_LINE; n = len(r["x"])
    s = np.arange(a, b, 1.0)
    at_, off = np.array([c[0] for c in course], float), np.array([c[1] for c in course], float)
    k = np.clip(np.searchsorted(at_, s, side="right") - 1, 0, len(at_) - 2)
    t = np.clip((s - at_[k]) / (at_[k + 1] - at_[k]), 0, 1); t = t * t * (3 - 2 * t)
    away = off[k] * (1 - t) + off[k + 1] * t
    calm = np.ones_like(s)
    if road == 4: calm = (.25 + .45 * smooth(25, 70, np.abs(s - BRIDGE_U))) * (1 - .35 * smooth(WORKS_U[0] + 260, WORKS_U[0] + 300, s) * smooth(WORKS_U[0] + 460, WORKS_U[0] + 420, s))
    f1, f2 = wild.uniform(0, 6.28, 2)
    if road == 4:
        for u_, much in WINDS.items():
            by = smooth(75, 45, np.abs(s - u_)); calm = calm * (1 - .85 * by); away = away + much * np.sin((s - u_) * 2 * np.pi / 120) * by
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
    if road == 4: wide += .8 + 2.4 * smooth(24, 9, np.abs(s - FALLS_U))  # The pool under the waterfall.
    if road == 4: white = np.maximum(white, .9 * smooth(8, 3, np.abs(s - FALLS_U))); white = np.maximum(white, .45 * smooth(0, 4, s - FALLS_U) * smooth(38, 8, s - FALLS_U))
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
stream(4, 170, VALLEY_LINE["gate"] - 180, [(0, -40), (1330, -40), (BRIDGE_U - 34, -31), (BRIDGE_U + 34, 31), (1680, 40), (1960, 40), (WORKS_U[0], 33), (WORKS_U[0] + 200, 52), (WORKS_U[0] + 270, 43), (WORKS_U[0] + 450, 43), (WORKS_U[0] + 540, 60), (WORKS_U[1], 40), (9999, 40)], 3.0, 1)
MAIN = rivers[-1]


def beside_river(u):
    """Where the river passes this spot of the smooth line: its point, away from the road (unit), downstream (unit)."""
    i = int(np.argmin(np.abs(MAIN["s"] - u)))
    t = np.array([MAIN["x"][i + 4] - MAIN["x"][i - 4], MAIN["z"][i + 4] - MAIN["z"][i - 4]]); t /= np.linalg.norm(t)
    p = np.array([MAIN["x"][i], MAIN["z"][i]]); d = np.array([t[1], -t[0]])
    j = int(u / STEP)
    if (p + d * 9 - [VALLEY_LINE["x"][j], VALLEY_LINE["z"][j]]) @ d < 0: d = -d
    return i, p, d, t


# The cave: a stream from inside the hill, with a place of its own in the bank of the river.
fall_i, fall_p, fall_d, fall_t = beside_river(FALLS_U)
cave_i, cave_p, cave_d, cave_t = beside_river(CAVE_U)
MAIN["open"] = np.where(np.abs((MAIN["x"] - cave_p[0]) * cave_t[0] + (MAIN["z"] - cave_p[1]) * cave_t[1]) < 5.2, 1, 0) * (np.hypot(MAIN["x"] - cave_p[0], MAIN["z"] - cave_p[1]) < 12)
if cave_t[0] * cave_d[1] - cave_t[1] * cave_d[0] > 0: MAIN["open"] *= 2  # 1 = no left bank here, 2 = no right bank.
ends = np.array([cave_p + cave_d * 46 + cave_t * 12, cave_p + cave_d * 33 + cave_t * 5, cave_p + cave_d * 22, cave_p + cave_d * 12, cave_p + cave_d * 5 + cave_t * 1.5, cave_p + cave_d * .8 + cave_t * 7.5, cave_p + cave_t * 15])
from scipy.interpolate import CubicSpline as Curve
long_ = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(ends, axis=0), axis=1))])
at_ = np.arange(0, long_[-1], 1.5)
line_ = np.stack([Curve(long_, ends[:, k])(at_) for k in (0, 1)], 1)
low_ = MAIN["y"][cave_i + 9]
rivers.append(dict(x=line_[:, 0], z=line_[:, 1], y=low_ + .05 + .35 * smooth(34, 18, at_), white=.55 * smooth(5, 1, np.abs(at_ - 27)), wide=np.interp(at_, [0, 30, 40, long_[-1]], [2.9, 3.0, 3.0, 1.6]), road=4, s=np.full(len(at_), CAVE_U), open=np.full(len(at_), 3)))
rx, rz, ry = (np.concatenate([r[k] for r in rivers]) for k in ("x", "z", "y"))
rtree = cKDTree(np.c_[rx, rz])
flow, rwho = rtree.query(np.c_[gx.ravel(), gz.ravel()])
flow, rwho = flow.reshape(gx.shape), rwho.reshape(gx.shape)

# --- what lies beside the river road ------------------------------------------------------------------------
# Close to the water you see it; further away stand trees in between, and behind a meadow or a wood you only hear it.
# On the other side the hill goes up, nearly everywhere.
flat = roads[4]; on_flat = np.arange(len(flat["x"])) * STEP
gap = gaussian_filter1d(cKDTree(np.c_[MAIN["x"], MAIN["z"]]).query(np.c_[flat["x"], flat["z"]])[0], 6 / STEP)
wet = (on_flat > BRIDGE).astype(int)  # The side of the river: left as far as the bridge, then right.
near_water = np.where(gap < 34, VALE, np.where(gap < 49, SHADE, LEVEL))
tight = [k for k in range(1, len(gap) - 1) if gap[k] <= gap[k - 1] and gap[k] < gap[k + 1] and gap[k] < 30]
uphill = np.full(len(gap), BANK)
for k in tight[1::2]: uphill[max(0, k - int(34 / STEP)):k + int(30 / STEP)] = ROCK  # Between the rock and the water.
for side_ in (0, 1): lie[4][side_] = np.where(wet == side_, near_water, uphill)
scene(4, 0, 200, LEVEL, BANK); scene(4, BRIDGE - 48, BRIDGE + 48, VALE, VALE); scene(4, WORKS[0], WORKS[1], OPEN, OPEN)
for spot in ("falls", "cave"): scene(4, PLACES[spot] - 80, PLACES[spot] + 20, VALE, None)  # An open view.
scene(4, PLACES["ponies"] - 30, PLACES["ponies"] + 30, None, MEADOW)
scene(4, PLACES["jump"] - 42, PLACES["jump"] + 36, SLOPE, MEADOW)
scene(4, PLACES["safari"] - 6, PLACES["safari_end"] + 6, SLOPE, MEADOW)
scene(4, gate_s - 300, gate_s - 110, LEVEL, LEVEL); scene(4, gate_s - 110, 9999, OPEN, OPEN)
print("river road: %.0f m, water %.0f..%.0f m away, in sight %.0f %%, through the trees %.0f %%" % (on_flat[-1], gap[500:-800].min(), gap[500:-800].max(), 100 * (near_water == VALE).mean(), 100 * (near_water == SHADE).mean()))
print("places", {k: round(q) for k, q in PLACES.items()}, "bridge %.0f works %.0f..%.0f" % (BRIDGE, *WORKS), "water there", {k: round(float(gap[int(q / STEP)])) for k, q in PLACES.items()})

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
    share = [blur(lie[index] == k) for k in range(9)]
    here = [np.where(to_right, w[1][ir], w[0][ir]) for w in share]
    shoulder = np.concatenate([np.full(int((q["to"] - q["from"]) / STEP), float(q["bank"])) for q in r["spans"]])
    shoulder = np.concatenate([shoulder, np.zeros(len(r["x"]))])[:len(r["x"])]
    shoulder = np.maximum(sum(share[k] * NEAR[k] for k in range(9)), np.where(share[VALE] + share[SHADE] > .5, -9, shoulder))
    r["left"], r["right"] = gaussian_filter1d(shoulder[0], 12), gaussian_filter1d(shoulder[1], 12)
    lip = np.where(to_right, r["right"][ir], r["left"][ir])
    yr = ry[rwho]
    beyond = yr + .9 + 27 * smooth(12, 125, flow) + 2.0 * rough * smooth(14, 60, flow)
    # Which side of the water? Whoever is nearer to the road than the stream is, is on this side.
    span_ = np.hypot(rx[rwho] - r["x"][ir], rz[rwho] - r["z"][ir])
    down = y - .6 + (yr + .7 - y + .6) * smooth(9, np.maximum(span_ - 12, 20), dr)
    ground_ = [y - .5, y - .5 + 4.0 * smooth(16, 80, dr) + 1.3 * rough * smooth(15, 45, dr),
               y + 1.2 + 15 * smooth(9, 66, dr) + 2.0 * rough * smooth(15, 50, dr), y + 2.0 + 21 * smooth(8, 46, dr) + 2.6 * rough * smooth(15, 50, dr),
               np.where(dr < span_, down, beyond), y - .5 + 1.0 * rough * smooth(14, 50, dr) + 3 * smooth(40, 110, dr), y - .7 + 1.0 * bumps * smooth(18, 80, dr),
               y + .1 + 11 * smooth(10, 74, dr) + 1.2 * rough * smooth(18, 55, dr), np.where(dr < span_, down, beyond)]
    if index == 4:  # Towards the river everything goes down, woods and meadows too.
        to_water = to_right == (ir * STEP > BRIDGE)
        for k in (LEVEL, MEADOW): ground_[k] = np.where(to_water & (ir * STEP < gate_s - 300), ground_[VALE], ground_[k])
    w = (1 / (dr + 1)) ** 5 * (dr < 600)
    total += sum(h * g for h, g in zip(here, ground_)) * w; weight += w
    first = [np.full_like(dr, q) for q in START]; first[VALE] = first[SHADE] = np.minimum(span_, 60 if index != 4 else 75) + 13
    if index == 4: first[MEADOW] = first[VALE]
    if index == 4: first[OPEN] = np.where((ir * STEP > WORKS[0] - 20) & (ir * STEP < WORKS[1] + 20), 60.0, START[OPEN])
    begin += sum(h * q for h, q in zip(here, first)) * w; mostly += w
    lips = np.where(dr < 17, np.minimum(lips, y + lip * smooth(8, 13, dr) - .55 - .35 * (1 - smooth(12, 17, dr))), lips)
land = np.minimum(total / weight, lips)
begin = begin / np.maximum(mostly, 1e-30)
bed = smooth(17, 11, flow)
land = land * (1 - bed) + np.minimum(land, ry[rwho] - 1.1) * bed


def cliff(i, p, d, t, high, back, wide, deep):
    """Across the river the hill comes right down to the water: for the waterfall and the cave. `deep` keeps a hole free."""
    global land
    a_, b_ = (gx - p[0]) * d[0] + (gz - p[1]) * d[1], np.abs((gx - p[0]) * t[0] + (gz - p[1]) * t[1])
    m = smooth(wide, wide * .5, b_) * smooth(100, 55, a_) * (a_ > 0)
    hill = MAIN["y"][i] + high * smooth(back, back + 15, a_)
    land = land * (1 - m) + np.maximum(land, hill) * m
    side_ = (gx - p[0]) * t[0] + (gz - p[1]) * t[1]  # Further in the passage bends to this side.
    hole = (side_ > -15) & (side_ < 15 + 8 * smooth(18, 34, a_)) & (a_ > 2) & (a_ < deep)
    land = np.where(hole, MAIN["y"][i] - 2.0, land)


cliff(fall_i, fall_p, fall_d, fall_t, 18.0, 15.0, 58.0, 0.0)
cliff(cave_i, cave_p, cave_d, cave_t, 19.0, 14.0, 62.0, 52.0)
# What make_flanders.py asks for later on; here there is no canal.
canal, mx, mz, ma, water_y = {"from": 0.0, "to": 0.0}, 0.0, 0.0, 0.0, 0.0
river, bed = np.zeros_like(land), flow < 13
