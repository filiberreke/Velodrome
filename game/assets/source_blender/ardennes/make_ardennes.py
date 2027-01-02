"""Bakes the roads around Villers Pratte for the easter egg of free training.

    python3 make_ardennes.py <folder> [map.png]

Runs ../flanders/make_flanders.py with other roads and another landscape: the road from
Ghent over La Redoute and the Rosier, the road back over the Stockeu, and the plateau in
between that closes the loop, and the flat way round the Stockeu. Writes terrain.glb, land.jpg and flanders.json there;
pack_ardennes.gd turns the last one into ardennes.res. Lengths are shortened, the average
slopes are the real ones: La Redoute 9.4 %, Rosier 5.9 %, Stockeu 12.5 %.
"""
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / 'flanders' / 'make_flanders.py'
source = SOURCE.read_text(encoding='utf-8')


def change(old, new, count=1):
    global source
    assert source.count(old) == count, 'make_flanders.py has changed: ' + old
    source = source.replace(old, new)


def cut(first, last, new):
    """Replaces everything from `first` up to (not including) `last`."""
    global source
    a = source.index(first); b = source.index(last, a)
    source = source[:a] + new + source[b:]


ROADS = '''
ROAD_OUT = dict(start=(0.0, 0.0), heading=0.0, base=8.0, sections=[
    ("tunnel", 3.4, 0, 0, [[45, 0]]),
    ("river", 3.4, 0, 0, [[250, 0]]),
    ("foot", 3.2, 0, 0.3, [[70, 2]]),
    ("redoute", 2.9, 0, 0.9, [[150, 4.5], [120, 7.5], [160, 8.5], [130, 10.5], [90, 14.5], [70, 19], [70, 13], [130, 6.5]]),
    ("plateau", 3.2, 0, 0, [[190, 0.4]]),
    ("descent", 3.3, 0, 0.6, [[620, -7]]),
    ("woods", 3.1, 0, 0.7, [[120, 1.0], [120, -1.0], [120, 0]]),
    ("foot", 3.0, 0, 0.4, [[70, 2]]),
    ("rosier", 3.1, 0, 1.0, [[160, 4.5], [180, 6.5], [180, 5.0], [180, 7], [120, 5], [120, 8.5], [100, 6.5], [60, 3.5]]),
    ("fagnes", 3.2, 0, 0, [[170, 0.3]]),
    ("circuit", 3.8, 0, 0.7, [[940, -8]]),
    ("town", 3.9, .0035, 0, [[430, -0.4]]),
    ("plaza", 3.6, 0, 0, [[120, 0]]),
    ("tunnel", 3.0, 0, 0, [[60, 0]])],
    plan=[70, (160, -28), 200, (110, 40), 120, (90, -55), 60, (120, 50), 150, (70, -40), 90, (150, 35), 120,
          130, (140, -45), 110, (90, 60), 160, (120, -35), 120,
          90, (110, 40), 130, (150, -30), 70,
          60, (80, -50), 110, (60, 75), 150, (100, -66), 250, (75, 62), 140, (180, -20), 260,
          90, (95, 60), 100, (70, -75), 110, (85, 70), 90, (110, -60), 150, (160, 10), 110,
          60, (120, 25), 90, (80, -35), 320])
ROAD_BACK = dict(sections=[
    ("tunnel", 3.0, 0, 0, [[60, 0]]),
    ("plaza", 3.6, 0, 0, [[110, 0]]),
    ("town", 3.9, .0035, 0, [[250, 0.6]]),
    ("stockeu", 2.6, 0, 1.4, [[70, 8], [90, 12], [110, 14.5], [80, 18], [70, 15], [80, 11], [60, 6]]),
    ("fagnes", 3.2, 0, 0, [[330, 0.3]]),
    ("descent", 3.3, 0, 0.6, [[620, -7]]),
    ("woods", 3.1, 0, 0.7, [[260, 0]]),
    ("foot", 3.0, 0, 0.4, [[60, 2]]),
    ("faucons", 3.0, 0, 0.9, [[90, 7], [110, 10.5], [90, 12], [70, 8.5], [80, 4.5]]),
    ("plateau", 3.2, 0, 0, [[130, 0.4]]),
    ("descent", 3.3, 0, 0.6, [[1010, -8]]),
    ("border", 3.6, 0, 0, [[230, 0]]),
    ("tunnel", 3.4, 0, 0, [[50, 0]])],
    plan=[60, 95, (55, -62), 140, (60, 40), 90, (45, -80), 80, (38, 120), 60, (45, -70), 110, (120, 20), 190,
          200, (150, -40), 90, (90, 95), 130, (110, -45), 90,
          60, (130, 25), 120,
          50, (90, -45), 100, (80, 50), 120, (150, -30), 130,
          120, (100, 70), 150, (75, -85), 160, (95, 60), 170, (140, -30), 420])
TIMED = ["redoute", "rosier", "stockeu", "faucons", "ambleve"]
FORK = 190.0       # metres past the top of the Stockeu: left to Ghent, right around
JOIN = 300.0       # metres before the top of the Rosier where the loop comes in
VALLEY = 342.0     # on the way out of town: straight on is the Stockeu, left the old railway line
VALLEY_IN = 130.0  # metres before the end of the woods where that line comes back
FLAT = 2160.0      # past the valley, before the Roche-aux-Faucons: left, back to town along the river
LAP_IN = 300.0     # on the way out of town again, for whoever rides another lap
GATE_TURN = 119.0  # radius of the last bend; straight on is the east gate of the Velodrome
'''
cut('ROAD_OUT = dict(', '\n\ndef walk(road):', ROADS.strip() + '\n')
cut('# --- the canal: out of a wood', 'for name, r in zip(("out", "back"), roads):', '')  # No canal in these hills.
change('roads = [ROAD_OUT, ROAD_BACK]\n\nfor name, r in zip(("out", "back"), roads):', '''
def station(road, key, at_end=True):
    s = [q for q in road["spans"] if q["key"] == key][0]
    return s["to"] if at_end else s["from"]


# The plateau between the Stockeu and the last ramp of the Rosier: a smooth line that leaves
# one road and slides into the other.
ROAD_LOOP = {}
def close_the_loop():
    fork, join = station(ROAD_BACK, "stockeu") + FORK, station(ROAD_OUT, "rosier") - JOIN
    f, j = int(fork / STEP), int(join / STEP)
    a, b = (np.array([r["x"][i], r["z"][i]]) for r, i in ((ROAD_BACK, f), (ROAD_OUT, j)))
    da, db = (np.array([np.sin(r["angle"][i]), -np.cos(r["angle"][i])]) for r, i in ((ROAD_BACK, f), (ROAD_OUT, j)))
    pull = LOOP_PULL
    t = np.linspace(0, 1, 40001)[:, None]
    p0, p1, p2, p3 = a, a + da * pull[0], b - db * pull[1], b
    line = (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    n = int(run[-1] / STEP)
    s = np.arange(n) * STEP
    x, z = np.interp(s, run, line[:, 0]), np.interp(s, run, line[:, 1])
    dx, dz = np.gradient(x), np.gradient(z)
    angle = np.unwrap(np.arctan2(dx, -dz))
    bend = np.gradient(angle, STEP)
    length = n * STEP
    y0, y1, g0, g1 = ROAD_BACK["y"][f], ROAD_OUT["y"][j], ROAD_BACK["grade"][f] / 100, ROAD_OUT["grade"][j] / 100
    u = s / length
    y = (2 * u ** 3 - 3 * u ** 2 + 1) * y0 + (u ** 3 - 2 * u ** 2 + u) * length * g0 + (-2 * u ** 3 + 3 * u ** 2) * y1 + (u ** 3 - u ** 2) * length * g1
    y += 1.6 * np.sin(u * np.pi * 6) * np.sin(u * np.pi) ** 2
    third = [0, round(length * .36), round(length * .72), length]
    ROAD_LOOP.update(start=tuple(a), x=x, z=z, y=y, bend=bend, angle=angle, grade=np.gradient(y, STEP) * 100, spans=[
        dict(key=k, **{"from": float(q), "to": float(w)}, half=h, crr=0, bank=c, steep=3.0, grade=0.0) for k, q, w, h, c in zip(("fagnes", "woods", "fagnes"), third[:-1], third[1:], (3.1, 3.1, 3.1), (0, .7, 0.4))])
    limit = np.minimum(np.sqrt(7.5 / np.maximum(np.abs(bend), 1e-4)), 40.0)
    for i in range(len(limit) - 2, -1, -1): limit[i] = min(limit[i], np.sqrt(limit[i + 1] ** 2 + 2 * 3.5 * STEP))
    ROAD_LOOP["limit"] = limit
    print("loop %.0f m, tightest bend %.0f m, slope %.1f..%.1f %%" % (length, 1 / np.abs(bend[4:-4]).max(), ROAD_LOOP["grade"].min(), ROAD_LOOP["grade"].max()))
    return fork, join


def iron(x, z, times):
    """Joints out; the ends stay where they are and keep their direction."""
    u, v = x.copy(), z.copy()
    for _ in range(times):
        u[4:-4] += .25 * (u[3:-5] - 2 * u[4:-4] + u[5:-3]); v[4:-4] += .25 * (v[3:-5] - 2 * v[4:-4] + v[5:-3])
    at = np.arange(len(x)) * STEP
    k = smooth_(0, 45, at) * smooth_(at[-1], at[-1] - 45, at)
    return x + (u - x) * k, z + (v - z) * k


# The railway of long ago, now a path for bicycles: along the river, around the Stockeu.
ROAD_VALLEY = {}
def lay_the_railway():
    leave, back = VALLEY, station(ROAD_BACK, "woods") - VALLEY_IN
    point = lambda s: np.array([ROAD_BACK["x"][int(s / STEP)], ROAD_BACK["z"][int(s / STEP)]])
    ahead = lambda s: np.array([np.sin(ROAD_BACK["angle"][int(s / STEP)]), -np.cos(ROAD_BACK["angle"][int(s / STEP)])])
    left = lambda d: np.array([d[1], -d[0]])
    a, b, da, db = point(leave), point(back), ahead(leave), ahead(back)
    via = [a] + [a + da * along + left(da) * aside for along, aside in VIA] + [b]
    tangents = [da * 150] + [(via[i + 1] - via[i - 1]) * .5 for i in range(1, len(via) - 1)] + [db * 520]
    line = []
    for i in range(len(via) - 1):
        size = np.linalg.norm(via[i + 1] - via[i])
        m0, m1 = (t / np.linalg.norm(t) * size * (1.0 if 0 < k < len(via) - 1 else 1.15) for t, k in ((tangents[i], i), (tangents[i + 1], i + 1)))
        t = np.linspace(0, 1, 8000, endpoint=i == len(via) - 2)[:, None]
        line.append((2 * t ** 3 - 3 * t ** 2 + 1) * via[i] + (t ** 3 - 2 * t ** 2 + t) * m0 + (-2 * t ** 3 + 3 * t ** 2) * via[i + 1] + (t ** 3 - t ** 2) * m1)
    line = np.concatenate(line)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    n = int(run[-1] / STEP); s = np.arange(n) * STEP; length = n * STEP
    x, z = np.interp(s, run, line[:, 0]), np.interp(s, run, line[:, 1])
    # A railway bends slowly: iron out the joints, ends fixed.
    x, z = iron(x, z, 900)
    angle = np.unwrap(np.arctan2(np.gradient(x), -np.gradient(z)))
    bend = np.gradient(angle, STEP)
    f, j = int(leave / STEP), int(back / STEP)
    y0, y1, g0, g1 = ROAD_BACK["y"][f], ROAD_BACK["y"][j], ROAD_BACK["grade"][f] / 100, ROAD_BACK["grade"][j] / 100
    u = s / length
    y = (2 * u ** 3 - 3 * u ** 2 + 1) * y0 + (u ** 3 - 2 * u ** 2 + u) * length * g0 + (-2 * u ** 3 + 3 * u ** 2) * y1 + (u ** 3 - u ** 2) * length * g1
    ends = [0, 60, round(length * .40), round(length * .70), length]
    ROAD_VALLEY.update(start=tuple(a), x=x, z=z, y=y, bend=bend, angle=angle, grade=np.gradient(y, STEP) * 100, spans=[
        dict(key=k, **{"from": float(q), "to": float(w)}, half=h, crr=0, bank=c, steep=3.0, grade=0.0) for k, q, w, h, c in zip(("town", "ravel", "woods", "ravel"), ends[:-1], ends[1:], (3.6, 2.9, 2.9, 2.9), (0, .3, .5, .3))])
    limit = np.minimum(np.sqrt(7.5 / np.maximum(np.abs(bend), 1e-4)), 40.0)
    for i in range(len(limit) - 2, -1, -1): limit[i] = min(limit[i], np.sqrt(limit[i + 1] ** 2 + 2 * 3.5 * STEP))
    ROAD_VALLEY["limit"] = limit
    print("railway %.0f m instead of %.0f, tightest bend %.0f m, slope %.1f..%.1f %%" % (length, back - leave, 1 / np.abs(bend[4:-4]).max(), ROAD_VALLEY["grade"].min(), ROAD_VALLEY["grade"].max()))
    return leave, back


# The flat way home: around the outside of the railway, along the river, over its old stone bridge
# and through the industrial estate. The last bend leads into town for another lap. First a smooth
# line through the valley (VALLEY_LINE); the river keeps to that, and the road winds around it: now
# beside the water, now a meadow or a wood away from it. Places are given in metres along the smooth line.
ROAD_FLAT, ROAD_GATE, VALLEY_LINE = {}, {}, {}
def ease_limit(road):
    limit = np.minimum(np.sqrt(7.5 / np.maximum(np.abs(road["bend"]), 1e-4)), 40.0)
    for i in range(len(limit) - 2, -1, -1): limit[i] = min(limit[i], np.sqrt(limit[i + 1] ** 2 + 2 * 3.5 * STEP))
    road["limit"] = limit


def lay_the_river_road():
    i, j = int(FLAT / STEP), int(LAP_IN / STEP)
    point = lambda k: np.array([ROAD_BACK["x"][k], ROAD_BACK["z"][k]])
    course = lambda k: ROAD_BACK["angle"][k]
    head = lambda t: np.array([np.sin(t), -np.cos(t)])
    left = lambda t: np.array([-np.cos(t), -np.sin(t)])
    a, b, ta, tb = point(i), point(j), course(i), course(j)
    # Away from the road to Ghent: a bend to the left.
    first = ta - np.radians(98)
    turn = [a + left(ta) * 84 - left(t) * 84 for t in np.linspace(ta, first, 9)]
    # Into town: straight at the gate, then all the way round to the left.
    door = ROAD_OUT["angle"][-1]
    hall = np.array([(ROAD_OUT["x"][-120] + ROAD_BACK["x"][120]) / 2, (ROAD_OUT["z"][-120] + ROAD_BACK["z"][120]) / 2]) + head(door) * 43.0
    portal = hall + np.array([np.cos(door), np.sin(door)]) * 97.0  # The gate house, a wing of the hall.
    west = door - np.pi / 2
    tb_ = tb - 2 * np.pi * np.round((tb - west) / 2 / np.pi)
    if tb_ > west: tb_ -= 2 * np.pi
    k = b - (left(west) - left(tb_)) * GATE_TURN  # Where that bend has to start ...
    reach = (portal - k) @ head(west)
    off = (portal - k) @ left(west)
    print("gate: %.0f m straight on, %.1f m beside the line, bend of %.0f degrees" % (reach, off, np.degrees(west - tb_)))
    bend = [k + left(west) * GATE_TURN - left(t) * GATE_TURN for t in np.linspace(west, tb_, 14)]
    run_in = [k - head(west) * m for m in (260, 170, 80)]
    via = np.array(turn + [np.array(q, float) for q in RIVER_ROAD] + run_in + bend)
    # Through all points, even speed, then ironed.
    chord = np.concatenate([[0], np.cumsum(np.sqrt(np.linalg.norm(np.diff(via, axis=0), axis=1)))])
    from scipy.interpolate import CubicSpline
    line = np.stack([CubicSpline(chord, via[:, q], bc_type=((1, head(ta)[q] * np.sqrt(np.linalg.norm(via[1] - via[0]))), (1, head(tb)[q] * np.sqrt(np.linalg.norm(via[-1] - via[-2])))))(np.linspace(0, chord[-1], 90000)) for q in (0, 1)], 1)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    n = int(run[-1] / STEP); s = np.arange(n) * STEP * (run[-1] / ((n - 1) * STEP)); length = n * STEP
    x, z = np.interp(s, run, line[:, 0]), np.interp(s, run, line[:, 1])
    x, z = iron(x, z, 700)
    angle = np.unwrap(np.arctan2(np.gradient(x), -np.gradient(z)))
    VALLEY_LINE.update(x=x, z=z, angle=angle)
    # Now the bends: from one turning point to the next like a wave.
    along = np.arange(n) * STEP
    turns, off = (np.array(q, float) for q in zip(*WIND))
    q = np.clip(np.searchsorted(turns, along, side="right") - 1, 0, len(turns) - 2)
    t = np.clip((along - turns[q]) / (turns[q + 1] - turns[q]), 0, 1)
    off = gaussian_filter1d(off[q] + (off[q + 1] - off[q]) * (1 - np.cos(np.pi * t)) / 2, 9 / STEP)
    x, z = x + np.cos(angle) * off, z + np.sin(angle) * off
    run = np.concatenate([[0], np.cumsum(np.hypot(np.diff(x), np.diff(z)))])
    n = int(run[-1] / STEP); s = np.arange(n) * STEP * (run[-1] / ((n - 1) * STEP)); length = n * STEP
    x, z, along = np.interp(s, run, x), np.interp(s, run, z), np.interp(s, run, along)
    angle = np.unwrap(np.arctan2(np.gradient(x), -np.gradient(z)))
    s = np.arange(n) * STEP
    station = lambda u: float(round(np.interp(u, along, s)))  # On the road, beside this spot of the smooth line.
    global BRIDGE, WORKS, PLACES
    BRIDGE, WORKS = station(BRIDGE), (station(WORKS[0]), station(WORKS[1]))
    PLACES = {name: station(u) for name, u in PLACES.items()}
    gate_s = float(np.argmin(np.hypot(x - k[0], z - k[1])) * STEP) - 12.0
    # A hand's width down every metre, with a slow swell; only the bridge is a hill.
    y0, y1 = ROAD_BACK["y"][i], ROAD_BACK["y"][j]
    gate_u, end_u = along[int(gate_s / STEP)], along[-1]
    y = np.interp(along, [0, 120, 1000, 2000, 3000, 3900, gate_u - 60, gate_u + 170, end_u], [y0, y0, y0 - 6.0, y0 - 12.0, y0 - 18.0, y1 + 3.0, y1 - .35, y1 - .5, y1])
    y = gaussian_filter1d(y, 110 / STEP / 2, mode="nearest")
    y += .55 * np.sin(s / 95.0) * smooth_(150, 400, s) * smooth_(gate_s - 150, gate_s - 500, s)
    hump = 2.7 * smooth_(BRIDGE - 72, BRIDGE - 8, s) * smooth_(BRIDGE + 72, BRIDGE + 8, s)
    VALLEY_LINE["gate"] = gate_u
    VALLEY_LINE["y"] = np.interp(np.arange(len(VALLEY_LINE["x"])) * STEP, along, y)  # Without the bridge.
    y = y + hump
    blend = smooth_(length - 40, length, s); y = y * (1 - blend) + (y1 - (length - s) * ROAD_BACK["grade"][j] / 100) * blend
    ROAD_FLAT.update(start=tuple(a), x=x, z=z, y=y, bend=np.gradient(angle, STEP), angle=angle, grade=np.gradient(y, STEP) * 100)
    marks = [("woods", 3.1, .4, 200), ("ambleve", 3.1, .2, BRIDGE - 80), ("riverside", 3.1, .2, BRIDGE - 26), ("bridge", 3.3, 0, BRIDGE + 26), ("ravin", 3.1, .3, WORKS[0]), ("works", 3.8, 0, WORKS[1]), ("riverside", 3.1, .2, PLACES["safari"]), ("safari", 3.1, .2, PLACES["safari_end"]), ("riverside", 3.1, .2, gate_s - 330), ("woods", 3.1, .4, gate_s - 120), ("town", 3.7, 0, length)]
    spans, at = [], 0.0
    for key_, half_, bank_, to in marks:
        spans.append(dict(key=key_, **{"from": float(at), "to": float(to)}, half=half_, crr=0, bank=bank_, steep=3.0, grade=0.0)); at = to
    ROAD_FLAT["spans"] = spans
    ease_limit(ROAD_FLAT)
    print("river road %.0f m, gate at %.0f, tightest bend %.0f m, slope %.1f..%.1f %%, z from %.0f, x to %.0f" % (length, gate_s, 1 / np.abs(ROAD_FLAT["bend"][4:-4]).max(), ROAD_FLAT["grade"].min(), ROAD_FLAT["grade"].max(), z.min(), x.max()))
    # Straight on: into the hall by its east gate.
    g = int(gate_s / STEP); o = np.array([x[g], z[g]]); t0 = angle[g]
    want = np.arctan2(portal[0] - o[0], -(portal[1] - o[1])); want += 2 * np.pi * np.round((t0 - want) / 2 / np.pi)
    long = np.linalg.norm(portal - o)
    m = int((long + 34) / STEP); u = np.arange(m) * STEP
    # Leaves along the road itself and slides over to the axis of the gate.
    p0, p1, p2, p3 = o, o + head(t0) * long * .4, portal - head(west) * long * .35, portal
    t = np.linspace(0, 1, 9001)[:, None]
    curve = (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3
    curve = np.concatenate([curve, [portal + head(west) * q for q in np.arange(.5, 70, .5)]])
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(curve, axis=0), axis=1))])
    gx_, gz_ = np.interp(u, run, curve[:, 0]), np.interp(u, run, curve[:, 1])
    ang = np.unwrap(np.arctan2(np.gradient(gx_), -np.gradient(gz_)))
    ang += 2 * np.pi * np.round((t0 - ang[0]) / 2 / np.pi)
    floor = float(ROAD_OUT["y"][-1])
    gy = y[g] + (floor - y[g]) * smooth_(8, long - 15, u) + ROAD_FLAT["grade"][g] / 100 * u * smooth_(20, 0, u)
    ROAD_GATE.update(start=tuple(o), x=gx_, z=gz_, y=gy, bend=np.gradient(ang, STEP), angle=ang, grade=np.gradient(gy, STEP) * 100, spans=[
        dict(key="plaza", **{"from": 0.0, "to": float(round(long))}, half=3.6, crr=0, bank=0, steep=1.0, grade=0.0), dict(key="tunnel", **{"from": float(round(long)), "to": float(m * STEP)}, half=3.0, crr=0, bank=0, steep=0.0, grade=0.0)])
    ease_limit(ROAD_GATE)
    print("gate road %.0f m, tightest bend %.0f m" % (m * STEP, 1 / np.abs(ROAD_GATE["bend"][4:-4]).max()))
    return gate_s


def smooth_(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


fork_s, join_s = close_the_loop()
valley_s, valley_join_s = lay_the_railway()
gate_s = lay_the_river_road()
roads = [ROAD_OUT, ROAD_BACK, ROAD_LOOP, ROAD_VALLEY, ROAD_FLAT, ROAD_GATE]
for name, r in zip(("out", "back", "loop", "valley", "flat", "gate"), roads):''')
change('STEP = 0.5\n', '''STEP = 0.5
LOOP_PULL = (560.0, 620.0)
VIA = ((210.0, 72.0), (640.0, 155.0), (1190.0, -190.0))
RIVER_ROAD = ((1020, -3436), (1250, -3462), (1480, -3565), (1635, -3760), (1610, -3985), (1715, -4190), (1840, -4395), (1805, -4635), (1625, -4805), (1400, -4830), (1190, -4885), (1010, -5045), (785, -5140), (535, -5085), (290, -5012))
# All along that smooth line: lay_the_river_road() turns them into stations of the road itself.
BRIDGE = 1500.0       # Middle of the stone bridge.
WORKS = (2060.0, 2840.0)  # The industrial estate; there the road does not wind.
BRIDGE_U, WORKS_U, FALLS_U, CAVE_U = BRIDGE, WORKS, 549.0, 934.0
PLACES = dict(falls=549.0, cave=934.0, ponies=1668.0, jump=2960.0, safari=3085.0, safari_end=3375.0)
# Where the road turns back: [metres along the line, metres to the right of it]. The river lies 40 m to the
# left as far as the bridge, then 40 m to the right.
WIND = ((150, 0), (226, 23), (306, -17), (392, 31), (466, 2), (530, -17), (616, 30), (692, -14), (770, 24), (828, 10), (906, -18), (994, 32), (1072, -12), (1152, 27), (1232, -17), (1318, 21), (1420, 0),
        (1575, 0), (1664, -30), (1748, 14), (1838, -31), (1930, 13), (2030, 0), (2870, 0), (2958, -32), (3046, 14), (3124, -22), (3206, 15), (3290, -26), (3368, 12), (3456, -31), (3536, 16), (3620, -28), (3700, 15), (3784, -27), (3866, 12), (3950, -17), (4032, 13), (4112, -12), (4190, 0))
''')
change('default_rng(1913)  # first Tour of Flanders', 'default_rng(1892)  # first Liege-Bastogne-Liege')
change('REACH = 620.0', 'REACH = 540.0')
# The land itself: see ardennes_valleys.py.
cut('hills = noise(260, 3)', 'print("grid"', (HERE / 'ardennes_valleys.py').read_text(encoding='utf-8') + '''


def lift(road, s, lateral, ahead, wide, long, high):
    """A shoulder in the land beside a road: for the waterfall and the ends of the viaduct."""
    global land
    i = int(s / STEP); a = roads[road]["angle"][i]
    dx, dz = gx - roads[road]["x"][i], gz - roads[road]["z"][i]
    across_, along_ = dx * np.cos(a) + dz * np.sin(a), dx * np.sin(a) - dz * np.cos(a)
    m = smooth(wide, wide * .45, np.abs(across_ - lateral)) * smooth(long, long * .45, np.abs(along_ - ahead)) * smooth(17, 27, near)
    land = land * (1 - m) + np.maximum(land, roads[road]["y"][i] + high) * m


lift(4, PLACES["jump"], -62.0, 0.0, 44.0, 30.0, 17.0)  # From here they come down on their bicycles.
def dig(road, s, lateral, wide, long, deep):
    """The land falls away beside the road: there stands the house with the attic at eye level."""
    global land
    i = int(s / STEP); a = roads[road]["angle"][i]
    dx, dz = gx - roads[road]["x"][i], gz - roads[road]["z"][i]
    across_, along_ = dx * np.cos(a) + dz * np.sin(a), dx * np.sin(a) - dz * np.cos(a)
    m = smooth(wide, wide * .55, np.abs(across_ - lateral)) * smooth(long, long * .5, np.abs(along_)) * (across_ * np.sign(lateral) > 5.0)
    land = land * (1 - m) + np.minimum(land, roads[road]["y"][i] - deep) * m


ATTIC_S = join_s + 64.0
dig(0, ATTIC_S, -24.0, 26.0, 34.0, 6.4)
VIADUCT_S = station(ROAD_OUT, "redoute", False) + 118.0
def level(road, s, lateral, wide, long):
    """Flat land beside the road, for the street where the cars turn off before the tunnel."""
    global land
    i = int(s / STEP); a = roads[road]["angle"][i]
    dx, dz = gx - roads[road]["x"][i], gz - roads[road]["z"][i]
    across_, along_ = dx * np.cos(a) + dz * np.sin(a), dx * np.sin(a) - dz * np.cos(a)
    m = smooth(wide, wide * .6, np.abs(across_ - lateral)) * smooth(long, long * .5, np.abs(along_))
    land = land * (1 - m) + np.minimum(land, roads[road]["y"][i] - .5) * m


level(1, station(ROAD_BACK, "border") - 9.0, 34.0, 56.0, 34.0)
for side_ in (-1, 1): lift(0, VIADUCT_S, side_ * 250.0, side_ * 60.0, 120.0, 40.0, 19.0)
''')
change('kinds = [((108, 138, 58), 7), ((92, 124, 50), 7), ((124, 148, 66), 5), ((74, 106, 44), 4), ((134, 112, 78), 4), ((118, 96, 68), 3), ((170, 158, 92), 2), ((196, 186, 50), 1.6), ((150, 142, 98), 1.6)]',
       'kinds = [((98, 126, 58), 8), ((84, 114, 50), 8), ((112, 134, 66), 6), ((70, 98, 46), 5), ((120, 104, 74), 1.2), ((132, 128, 78), 2.4), ((150, 142, 98), 1.2)]')
cut('for end in (fairway[150]', 'shade = np.ones((H, W)', '')
cut('k = smooth(26, 36, open_water', 'cv2.imwrite(OUT + "/land.jpg"', '')
change('mask &= (near > 85) & (open_water.query(np.c_[gx.ravel(), gz.ravel()])[0].reshape(gx.shape) > 38)', 'mask &= near > 85')
change('canal=np.round(canal_line, 2).ravel().tolist(), canal_y=round(canal_y, 3), ', '')
cut('    cv2.polylines(view, [np.round((canal_line', '    for r in roads:', '')
change('wood = cv2.GaussianBlur(woods, (0, 0), 2.0).astype(np.float32)[..., None] / 255\nwood *= smooth(70, 90, np.where(d < 60, d, 99))[..., None]', '''
def clearing(p, wide):
    global forest
    forest &= np.hypot(gx - p[0], gz - p[1]) > wide


def disc(road, s, lateral, wide):
    """No woods around this place."""
    global forest
    i = int(s / STEP); a = roads[road]["angle"][i]
    forest &= np.hypot(gx - roads[road]["x"][i] - np.cos(a) * lateral, gz - roads[road]["z"][i] - np.sin(a) * lateral) > wide


forest = (near > np.where(begin < 1, 21, begin) + 3.0 * rough) & (flow > 17.5) & (near > 18.5)
for item in ((0, station(ROAD_OUT, "circuit", False) + 250, 88, 46), (0, ATTIC_S, -16, 30), (1, station(ROAD_BACK, "stockeu") + 34, -7.5, 24), (3, 390, -9, 26), (3, 390, 9, 20)): disc(*item)
for s_ in np.arange(-300, 300, 12): disc(0, VIADUCT_S, s_, 15)
disc(1, 2, 0, 125)
for s_ in np.arange(-78, 30, 9): disc(4, PLACES["jump"], s_, 15)
clearing(fall_p + fall_d * 14, 23); clearing(cave_p + cave_d * 14, 24); clearing(cave_p + cave_d * 36, 24)
wood = np.clip(cv2.resize(cv2.GaussianBlur(forest.astype(np.float32), (0, 0), .7), (W, H), interpolation=cv2.INTER_LINEAR), 0, 1)[..., None]
''')
change('image = image * (1 - wood) + np.array([52, 72, 34], np.float32)', 'image = image * (1 - wood) + np.array([46, 58, 34], np.float32)')
change('mask = cv2.resize(wood[..., 0], (nx, nz), interpolation=cv2.INTER_AREA) > .5\nmask &= near > 85', 'mask = forest')
change('canopy = np.where(inner, land + 11 + noise(20, 9) * 2.0 + noise(10, 11) * 1.3, land - 0.5)', 'canopy = np.where(inner, land + 7.5 + noise(20, 9) * 1.5 + noise(10, 11) * 1.6, land - 0.5)\nburied = cv2.erode(inner.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0')
change('mesh = tiles(land, near < REACH, "land")', 'mesh = tiles(land, (near < REACH) & ~buried, "land")')
change('stay = (~mask[j, i])', 'stay = (~mask[j, i]) & (near[j, i] > 26) & ~((prow[who2] == 4) & (near[j, i] < 100))')
change('data["timed"] = TIMED', 'data["timed"] = TIMED\ndata["marks"] = dict(fork=fork_s, join=join_s, viaduct=VIADUCT_S, attic=ATTIC_S, valley=valley_s, valley_join=valley_join_s, flat=FLAT, lap_in=LAP_IN, gate=gate_s, bridge=BRIDGE, **PLACES)\nfor name_, i_, p_, d_ in (("fall_at", fall_i, fall_p, fall_d), ("cave_at", cave_i, cave_p, cave_d)): data["marks"][name_] = [float(p_[0]), float(MAIN["y"][i_]), float(p_[1]), float(np.arctan2(-d_[0], -d_[1]))]\ndata["forest"] = np.where(forest & (near < 130), 2, np.where(forest & (near < 330), 1, 0)).astype(int).ravel().tolist()\ndata["rivers"] = [dict(road=r["road"], x=np.round(r["x"], 2).tolist(), z=np.round(r["z"], 2).tolist(), y=np.round(r["y"], 3).tolist(), white=np.round(r["white"], 2).tolist(), wide=np.round(r["wide"], 2).tolist(), open=r.get("open", np.zeros(len(r["x"]))).astype(int).tolist()) for r in rivers]\nfor road_, r in zip(data["roads"], roads):\n    road_["left"], road_["right"] = (np.round(r[k][::10], 3).tolist() for k in ("left", "right"))\nfor index, road_ in enumerate(data["roads"]): road_["lie"] = [lie[index][k][::10].tolist() for k in (0, 1)]')
exec(compile(source, str(SOURCE), 'exec'), {'__name__': 'ardennes', '__file__': str(SOURCE)})
