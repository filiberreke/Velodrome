"""Who brings the results of Wielerprono, and who works them out: the postman with a flat tyre,
the clerk with his one computer, and a snail.

    python build_works.py            (python with the bpy module, or blender --background --python)

Bodies come from crowd/people.py in postures of our own. Shape keys: Pomp = the other end of
the stroke of the pump, Blad = the sheet laid on the other pile. Driven by ardennes_works.gd.
"""
from pathlib import Path
import math, sys
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'crowd'))
import bpy
from mathutils import Matrix, Vector
import people
from vlib import *

OUT = HERE.parents[1] / 'ardennes'
NAMES = ['skin', 'hair', 'jersey', 'trousers', 'shoe', 'pupil', 'white', 'mouth', 'cap', 'dark', 'trim', 'metal', 'phone', 'brow']
COLOR = {'skin': 'e2ae8b', 'hair': '6b5a48', 'jersey': '2b3f78', 'trousers': '24304c', 'shoe': '1d1a18', 'pupil': '2a1d16', 'white': 'f6f4ee', 'mouth': 'b4645a', 'cap': '22305c', 'dark': '24272c',
         'trim': 'e8502c', 'metal': 'b9bec2', 'phone': '22262c', 'brow': '4a3427', 'frame': 'c8322c', 'rubber': '17191c', 'box': 'd2402e', 'paper': 'f4f1e4', 'carton': 'c9a06a', 'beige': 'd9d0b6', 'beige2': 'c4b999',
         'screen': '1f3a2c', 'glow': '58e08a', 'wood': '8a6440', 'cardigan': '8a7440', 'grey': 'a9a9a2', 'snail': 'b89a6c', 'shell': '9a5a34', 'shell2': 'd09a5c', 'steam': '6a5238'}
colors = {k: tuple(int(v[i:i + 2], 16) / 255 for i in (0, 2, 4)) for k, v in COLOR.items()}
n_ = lambda v: v.normalized()
people.BROW = getattr(people, 'BROW', 13)


people.ORIGINAL = people.pose_joints


def torso(j, td, nd, face, pelv=None):
    dm = j['dm']; pelv = pelv or j['PELV']; td, nd, face = n_(td), n_(nd), n_(face)
    belly = pelv + td * .13; chest = belly + td * .15; up = chest + td * .12; neck = up + nd * .11
    j.update(PELV=pelv, BELLY=belly, CHEST=chest, UCHEST=up, NECK_T=neck, HEAD_C=neck + nd * (dm['head_r'] * .92), face=face, nd=nd, td=td, props=[])
    return n_(Vector((1, 0, 0)) - td * td.x), up


def arms(j, side, up, wrists, hints, hands):
    for s in (1, -1):
        sh = up + side * (s * j['dm']['sw']) - j['td'] * .02
        elbow, w = two_bone(sh, wrists[s], j['dm']['ua'], j['dm']['fa'], hints[s])
        j[f'sh{s}'], j[f'elb{s}'], j[f'wr{s}'], j[f'hdir{s}'] = sh, elbow, w, n_(hands[s])


def legs(j, pelv, ank, hint):
    for s in (1, -1):
        hip = pelv + D(s * j['dm']['hw'], .01, -.03)
        knee, a = two_bone(hip, ank[s], j['dm']['thigh'], j['dm']['shin'], hint)
        j[f'hip{s}'], j[f'knee{s}'], j[f'ank{s}'], j[f'toe{s}'] = hip, knee, a, a + D(s * .02, .15, -.03)


def pumping(down):
    """Bent over the pump that stands between his feet."""
    def change(spec):
        j = people.ORIGINAL(spec)
        drop = .10 if down else 0.0
        pelv = D(0, -.12 - drop * .4, .86 - drop)
        side, up = torso(j, D(0, .52 + drop * 1.6, .86), D(0, .55, .82), D(0, 1, -.62), pelv)
        legs(j, pelv, {1: D(.17, .02, .085), -1: D(-.17, .02, .085)}, D(0, 1, .1))
        z = .52 if down else .86
        arms(j, side, up, {s: D(s * .10, .40, z) for s in (1, -1)}, {s: D(s * .8, -.35, .1) for s in (1, -1)}, {s: D(-s * .2, .35, -.9) for s in (1, -1)})
        return j
    return change


def shuffling(far):
    """At his desk: a sheet goes from the left pile to the right pile. No hurry."""
    def change(spec):
        j = people.ORIGINAL(spec)
        side, up = torso(j, D(0, .16, .98), D(0, .34, .94), D(-.10 if far else .10, 1, -.42))
        arms(j, side, up, {1: D(.24, .36, .80), -1: D(-.36, .40, .86) if not far else D(-.02, .44, .84)}, {1: D(.6, -.4, -.6), -1: D(-.7, -.3, -.4)}, {1: D(-.2, 1, -.2), -1: D(.1, 1, -.25)})
        return j
    return change


def bent(base, bones, there):
    """The points of `base` with every bone moved to its place in another posture."""
    moves = {k: (a, there[k][0], (b_ - a).normalized().rotation_difference((there[k][1] - there[k][0]).normalized())) for k, (a, b_) in bones.items()}
    points = []
    for v, w in zip(base.v, base.vw):
        total, at = 0.0, Vector()
        for name, k in w.items():
            if name not in moves: continue
            a, c, q = moves[name]; at += (c + q @ (v - a)) * k; total += k
        points.append(at / total if total > 1e-6 else v.copy())
    return points


def figure(name, spec, first, second, key, recolor):
    people.pose_joints = first; mb, j, bones = people.build_person(spec, 0, True)
    people.pose_joints = second; k = second(spec)
    points = bent(mb, bones, people.bone_segments(k))
    mb.ft = [recolor.get(NAMES[t], NAMES[t]) for t in mb.ft]
    ob = build_object(mb, name, mode='materials', colors=colors)
    ob.shape_key_add(name='Basis'); other = ob.shape_key_add(name=key)
    for p, q in zip(other.data, points): p.co = q
    return ob, j, k


def morph(name, key, make, a, b):
    """The same thing in two places."""
    m, q = MB(), MB(); make(m, a); make(q, b)
    ob = build_object(m, name, mode='materials', colors=colors)
    ob.shape_key_add(name='Basis'); other = ob.shape_key_add(name=key)
    for p, v in zip(other.data, q.v): p.co = v
    return ob


def save(file):
    bpy.ops.export_scene.gltf(filepath=str(OUT / file), export_format='GLB', export_yup=True, export_normals=True, export_animations=False, export_morph=True, export_morph_normal=True)
    print(file, sum(len(o.data.vertices) for o in bpy.data.objects if o.type == 'MESH'), 'vertices')


# --- the postman ------------------------------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
figure('Postbode', dict(sex='m', pose='stand_relaxed', hair='cap', top='jacket', bottom='pants'), pumping(False), pumping(True), 'Pomp', {})
stand = MB()
cyl(stand, D(0, .40, .02), D(0, .40, .40), .021, 'metal', None, 14)
box(stand, D(0, .40, .012), (.26, .07, .024), 'dark', None)
tube(stand, [D(0, .40, .05), D(.10, .46, .03), D(.35, .72, .03), D(.62, 1.02, .10)], .008, 'rubber', None, 8)
build_object(stand, 'Pomp', mode='materials', colors=colors)
def handle(m, z):
    cyl(m, D(0, .40, z - .36), D(0, .40, z), .008, 'metal', None, 8); cyl(m, D(-.16, .40, z), D(.16, .40, z), .017, 'dark', None, 10)
morph('Handvat', 'Pomp', handle, .83, .49)
# His bicycle, on its stand; the front tyre has had its day. It stands across his right, wheels along x.
bike = MB()
X = lambda x, z, y=1.05: D(x, y, z)
AXIS = Vector((0, 1, 0)); R = .335
rear, front = X(1.62, R), X(.55, R - .05)
def wheel(c, flat):
    k = 40; pts = []
    for i in range(k + 1):
        a = math.tau * i / k; q = c + Vector((math.cos(a) * R, 0, math.sin(a) * R))
        if flat and q.z < .035: q.z = .022
        pts.append(q)
    tube(bike, pts, [.026 if not (flat and p.z < .03) else .036 for p in pts], 'rubber', None, 8, ends=False)
    torus(bike, c, AXIS, R - .032, .010, 'metal', None, 30, 5); cyl(bike, c - AXIS * .05, c + AXIS * .05, .022, 'metal', None, 10)
    for i in range(12):
        a = math.tau * i / 12; tube(bike, [c, c + Vector((math.cos(a), 0, math.sin(a))) * (R - .035)], .0022, 'metal', None, 4, joints=False)
wheel(rear, False); wheel(front, True)
seat, head, bb = X(1.36, .86), X(.74, .86), X(1.20, .29)
for a, b_, r in ((head, bb, .021), (seat, bb, .019), (X(1.36, .80), rear, .011), (bb, rear, .012), (head, front, .016), (X(.80, .66), X(1.30, .62), .017)): tube(bike, [a, b_], r, 'frame', None, 10)
tube(bike, [head, X(.71, 1.02)], .014, 'metal', None, 8); tube(bike, [X(.71, 1.02, .78), X(.70, 1.05, 1.05), X(.71, 1.02, 1.32)], .013, 'metal', None, 8)
for y in (.76, 1.34): cyl(bike, X(.71, 1.02, y - .05), X(.72, 1.02, y + .05), .018, 'rubber', None, 8)
sphere(bike, X(1.40, .95), (.15, .085, .035), 'dark', None, (14, 7)); tube(bike, [seat, X(1.38, .93)], .012, 'metal', None, 8)
for s in (-1, 1): box(bike, X(1.70, .62, 1.05 + s * .20), (.46, .19, .40), 'box', None, bevel=.06); box(bike, X(1.70, .835, 1.05 + s * .20), (.48, .21, .03), 'trim', None, bevel=.1)
box(bike, X(.44, .92), (.36, .46, .30), 'box', None, bevel=.05)
for k in range(5): box(bike, X(.35 + k * .045, 1.10 + .02 * (k % 2)), (.012, .30, .20), 'paper' if k % 2 else 'carton', None, M=Matrix.Rotation(.12 * (k - 2), 3, 'Y'))
tube(bike, [bb + D(0, .02, 0), X(1.28, .02, 1.28)], .010, 'metal', None, 6); cyl(bike, bb - AXIS * .07, bb + AXIS * .07, .075, 'dark', None, 18)
for s in (1, -1): tube(bike, [bb + AXIS * .07 * s, bb + AXIS * .08 * s + Vector((0, 0, .16 * s))], .010, 'metal', None, 6); box(bike, bb + AXIS * .12 * s + Vector((0, 0, .16 * s)), (.09, .08, .02), 'rubber', None)
build_object(bike, 'Postfiets', mode='materials', colors=colors)
# What fell off it.
post = MB(); import random
rnd = random.Random(19)
for x, y, s in ((-.75, .60, .30), (-.45, 1.02, .24), (-1.08, .96, .34), (2.35, .72, .30)): box(post, D(x, y, s * .36), (s * 1.25, s * .85, s * .72), 'carton', None, M=Matrix.Rotation(rnd.uniform(-.6, .6), 3, 'Z')); box(post, D(x, y, s * .725), (s * 1.0, s * .10, .006), 'trim', None, M=Matrix.Rotation(rnd.uniform(-.2, .2), 3, 'Z'))
for k in range(46): box(post, D(rnd.uniform(-1.5, 2.7), rnd.uniform(.10, 1.9), .010 + .003 * (k % 5)), (.23, .16, .003), 'paper', None, M=Matrix.Rotation(rnd.uniform(0, 3), 3, 'Z') @ Matrix.Rotation(rnd.uniform(-.06, .06), 3, 'X'))
build_object(post, 'Uitslagen', mode='materials', colors=colors)
save('postman.glb')

# --- the clerk ----------------------------------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
_, j, k = figure('Klerk', dict(sex='m', pose='seat_relaxed', hair='buzz', top='polo', bottom='pants'), shuffling(False), shuffling(True), 'Blad', {'jersey': 'cardigan', 'hair': 'grey', 'trim': 'white'})
def sheet(m, at): box(m, at, (.21, .30, .004), 'paper', None, M=Matrix.Rotation(-.15, 3, 'X'))
morph('Blad', 'Blad', sheet, j['wr-1'] + D(0, .10, -.02), k['wr-1'] + D(0, .10, -.02))
desk = MB()
box(desk, D(0, .72, .735), (1.9, .85, .04), 'wood', None)
for x in (-.86, .86):
    for y in (.36, 1.08): box(desk, D(x, y, .36), (.06, .06, .72), 'wood', None)
box(desk, D(.62, .72, .40), (.44, .74, .60), 'wood', None)
box(desk, D(0, -.10, .40), (.44, .44, .06), 'dark', None); box(desk, D(0, -.33, .74), (.42, .05, .42), 'dark', None)
for a in range(5): tube(desk, [D(0, -.10, .12), D(math.cos(a * 1.2566) * .28, -.10 + math.sin(a * 1.2566) * .28, .04)], .018, 'dark', None, 6)
cyl(desk, D(0, -.10, .10), D(0, -.10, .38), .025, 'metal', None, 10)
# A screen as deep as it is wide.
M = Matrix.Rotation(-.30, 3, 'Z')
box(desk, D(.52, .86, .80), (.44, .40, .10), 'beige2', None, M=M, bevel=.08); box(desk, D(.52, .88, 1.06), (.42, .36, .38), 'beige', None, M=M, bevel=.12)
box(desk, D(.52, .88, 1.06) + M @ Vector((0, .24, -.01)), (.30, .20, .28), 'beige2', None, M=M, bevel=.2)
box(desk, D(.52, .88, 1.07) + M @ Vector((0, -.181, 0)), (.33, .012, .27), 'screen', None, M=M, bevel=.2)
for q in range(4): box(desk, D(.52, .88, 1.07) + M @ Vector((-.05 + .02 * (q % 2), -.190, .09 - q * .05)), (.17 - .04 * (q % 3), .004, .014), 'glow', None, M=M)
box(desk, D(.42, .52, .765), (.46, .17, .03), 'beige', None, M=Matrix.Rotation(-.2, 3, 'Z'), bevel=.15)
cyl(desk, D(.80, .48, .755), D(.80, .48, .85), .04, 'trim', None, 14)
# And the work: done on his right hand side, still to do everywhere else.
rnd = random.Random(7)
def pile(x, y, base, count):
    for q in range(count): box(desk, D(x + rnd.uniform(-.02, .02), y + rnd.uniform(-.02, .02), base + .014 + q * .028), (.23, .31, .027), 'paper' if q % 5 else 'carton', None, M=Matrix.Rotation(rnd.uniform(-.12, .12), 3, 'Z'))
pile(-.40, .56, .755, 3); pile(-.02, .62, .755, 1); pile(-.72, .64, .755, 26)
for x, y, c in ((-1.35, .5, 34), (-1.66, .72, 48), (-1.95, .45, 22), (-2.3, .1, 62), (-2.0, -.4, 80), (1.35, .5, 40), (1.66, .70, 52), (1.95, .45, 30), (2.3, .0, 70), (1.9, -.5, 86), (-1.1, -1.0, 74), (-.6, -1.25, 90), (0, -1.15, 82), (.6, -1.3, 96), (1.2, -1.0, 70), (-.95, 1.35, 14), (.98, 1.4, 17), (-1.6, 1.3, 26)): pile(x, y, 0, c)
build_object(desk, 'Bureau', mode='materials', colors=colors)
save('clerk.glb')

# --- the express mail ----------------------------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
s = MB()
tube(s, [D(0, -.52, .02), D(0, -.30, .06), D(0, 0, .09), D(0, .28, .09), D(0, .44, .16), D(0, .52, .27)], [.02, .07, .10, .09, .075, .06], 'snail', None, 14)
sphere(s, D(0, .55, .29), (.075, .085, .07), 'snail', None, (12, 8)); sphere(s, D(0, -.06, .34), (.10, .16, .16), 'shell2', None, (12, 8))
for x in (-1, 1):
    tube(s, [D(x * .03, .57, .33), D(x * .07, .62, .47)], [.012, .009], 'snail', None, 7); sphere(s, D(x * .07, .62, .48), (.022,) * 3, 'white', None, (8, 6)); sphere(s, D(x * .072, .638, .482), (.011,) * 3, 'pupil', None, (6, 5))
turns = 52
pts = [D(0, -.06 + math.cos(a) * .27 * q, .34 + math.sin(a) * .27 * q) for i in range(turns) for a, q in ((-1.2 + i * .30, 1 - i / turns * .92),)]
tube(s, pts, [max(.012, .125 * (1 - i / turns * .95)) for i in range(turns)], 'shell', None, 10)
tube(s, [p + D(.0, 0, 0) for p in pts], [max(.006, .128 * (1 - i / turns * .95)) * (1.0 if i % 6 < 1 else .90) for i in range(turns)], 'shell2', None, 10)
box(s, D(0, -.06, .712), (.30, .22, .02), 'paper', None, M=Matrix.Rotation(.08, 3, 'Y')); box(s, D(0, -.06, .727), (.31, .03, .006), 'trim', None, M=Matrix.Rotation(.08, 3, 'Y')); box(s, D(0, -.06, .727), (.03, .23, .006), 'trim', None, M=Matrix.Rotation(.08, 3, 'Y'))
build_object(s, 'Slak', mode='materials', colors=colors)
save('snail.glb')
