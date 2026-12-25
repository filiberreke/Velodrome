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
TIMED = ["redoute", "rosier", "stockeu", "faucons"]
FORK = 190.0       # metres past the top of the Stockeu: left to Ghent, right around
JOIN = 300.0       # metres before the top of the Rosier where the loop comes in
VALLEY = 342.0     # on the way out of town: straight on is the Stockeu, left the old railway line
VALLEY_IN = 72.0   # metres before the end of the woods where that line comes back
'''
cut('ROAD_OUT = dict(', '\n\ndef walk(road):', ROADS.strip() + '\n')
change('roads = [ROAD_OUT, ROAD_BACK]\nfor name, r in zip(("out", "back"), roads):', '''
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
    for _ in range(900):
        x[4:-4] += .25 * (x[3:-5] - 2 * x[4:-4] + x[5:-3]); z[4:-4] += .25 * (z[3:-5] - 2 * z[4:-4] + z[5:-3])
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


fork_s, join_s = close_the_loop()
valley_s, valley_join_s = lay_the_railway()
roads = [ROAD_OUT, ROAD_BACK, ROAD_LOOP, ROAD_VALLEY]
for name, r in zip(("out", "back", "loop", "valley"), roads):''')
change('STEP = 0.5\n', 'STEP = 0.5\nLOOP_PULL = (560.0, 620.0)\nVIA = ((210.0, 72.0), (640.0, 155.0), (1190.0, -190.0))\n')
change('default_rng(1913)  # first Tour of Flanders', 'default_rng(1892)  # first Liege-Bastogne-Liege')
change('hills = noise(260, 3) * 6.5 + noise(110, 4) * 2.0\nland = land + hills * smooth(25, 260, near) + 10.0 * smooth(300, 620, near)',
       'hills = noise(420, 3) * 17.0 + noise(150, 4) * 5.0\nland = land + hills * smooth(30, 330, near) + 26.0 * smooth(220, 620, near)')
# No canal and no bridge here: the Ambleve runs beside the first village.
change('canal, bridge = span[(1, "canal")], span[(0, "bridge")]', 'canal = span[(0, "river")]')
change('on_canal = (key[who] == 100 + ROAD_BACK["spans"].index(canal))', 'on_canal = (key[who] == ROAD_OUT["spans"].index(canal))')
cut('mid = int((bridge["from"]', 'print("grid"', '''mx = mz = ma = 0.0
water_y = float(ROAD_OUT["y"][int(canal["from"] / STEP)] - 1.1)
river = np.zeros_like(land)


def lift(road, s, lateral, ahead, wide, long, high):
    """A shoulder in the land beside a road: for the waterfall and the ends of the viaduct."""
    global land
    i = int(s / STEP); a = roads[road]["angle"][i]
    dx, dz = gx - roads[road]["x"][i], gz - roads[road]["z"][i]
    across_, along_ = dx * np.cos(a) + dz * np.sin(a), dx * np.sin(a) - dz * np.cos(a)
    m = smooth(wide, wide * .45, np.abs(across_ - lateral)) * smooth(long, long * .45, np.abs(along_ - ahead)) * smooth(17, 27, near)
    land = land * (1 - m) + np.maximum(land, roads[road]["y"][i] + high) * m


FALL_S = station(ROAD_OUT, "circuit", False) + 560.0
lift(0, FALL_S, -62.0, 0.0, 52.0, 62.0, 17.0)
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
change('if rng.random() < 0.13 and far > 120:', 'if rng.random() < 0.44 and far > 70:')
change('image = image * (1 - wood) + np.array([52, 72, 34], np.float32)', 'image = image * (1 - wood) + np.array([40, 60, 38], np.float32)')
change('wood *= smooth(70, 90, np.where(d < 60, d, 99))[..., None]', 'wood *= smooth(40, 58, d)[..., None]')
change('mask &= near > 85', 'mask &= near > 58')
change('canopy = np.where(inner, land + 11 + noise(20, 9) * 2.0 + noise(10, 11) * 1.3, land - 0.5)', 'canopy = np.where(inner, land + 13 + noise(20, 9) * 2.4 + noise(10, 11) * 2.6, land - 0.5)')
change('data["timed"] = TIMED', 'data["timed"] = TIMED\ndata["marks"] = dict(fork=fork_s, join=join_s, fall=FALL_S, viaduct=VIADUCT_S, attic=ATTIC_S, valley=valley_s, valley_join=valley_join_s)')
exec(compile(source, str(SOURCE), 'exec'), {'__name__': 'ardennes', '__file__': str(SOURCE)})
