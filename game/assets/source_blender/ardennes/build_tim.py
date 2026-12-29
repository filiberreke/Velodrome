"""Tim in his attic, on his Zwift Ride, playing Vélodrome while the race passes the window.

    python build_tim.py            (python with the bpy module, or blender --background --python)

The body comes from crowd/people.py, in a posture of our own: one hand on the bars, the other
waving. Shape keys: Trap1..Trap7 are the legs further around, one eighth of a turn each, and
Zwaai is the other end of the wave. The head is an object of its own, so that the game can
turn it. Legs, crank and wave are driven by venues/ardennes/ardennes_attic.gd.
"""
from pathlib import Path
import math, sys
HERE = Path(__file__).resolve().parent
CROWD = HERE.parent / 'crowd'
sys.path.insert(0, str(CROWD))
import bpy
from mathutils import Matrix, Vector
import people
from vlib import *
from PIL import Image, ImageDraw, ImageFont

bpy.ops.wm.read_factory_settings(use_empty=True)
OUT = HERE.parents[1] / 'ardennes'
CRANK, BB = .168, D(0, .02, .30)
SADDLE, BAR = D(0, -.19, .985), D(0, .47, 1.075)
ORIGINAL = people.pose_joints


def _n(v): return v.normalized()


def pose(turn, wave):
    def joints(_spec):
        dm = people.body_dims('m')
        j = dict(dm=dm, seated=True)
        pelv = SADDLE + D(0, .0, .085)
        td = _n(D(-.05, .34, .94)); nd = _n(D(0, .10, 1)); face = _n(D(0, 1, -.02))
        belly = pelv + td * .13; chest = belly + td * .15; uchest = chest + td * .12
        neck = uchest + nd * .115
        j.update(PELV=pelv, BELLY=belly, CHEST=chest, UCHEST=uchest, NECK_T=neck, HEAD_C=neck + nd * (dm['head_r'] * .95),
                 head_r=dm['head_r'] * 1.02, face=face, nd=nd, td=td, props=[])
        # Shoulders turned towards the window (his right), so that the shirt can be read.
        side = _n(Vector((1, 0, 0)) - td * td.x); front = _n(side.cross(td))
        if front.dot(D(0, 1, 0)) < 0: front = -front
        side = _n(side * math.cos(.62) + front * math.sin(.62))
        wrist = {1: BAR + D(.19, .02, .045), -1: uchest + (D(-.34, .10, .33) if not wave else D(-.19, .16, .39))}
        hint = {1: D(.5, -.3, -.9), -1: D(-.7, -.15, -.7)}
        hand = {1: D(-.1, 1, -.25), -1: D(-.16, .05, 1) if not wave else D(.30, .05, 1)}
        for s in (1, -1):
            hip = D(s * dm['hw'] * .92, -.17, pelv.z - .02)
            a = turn + (0 if s == 1 else math.pi)
            pedal = Vector((0, BB.y, BB.z)) + D(0, math.sin(a) * CRANK, math.cos(a) * CRANK)
            ankle = Vector((s * .115, pedal.y, pedal.z)) + D(0, -.075, .105 + .02 * math.cos(a))
            knee, ankle = two_bone(hip, ankle, dm['thigh'], dm['shin'], D(s * .10, 1, .5))
            sh = uchest + side * (s * dm['sw']) - td * .02
            elbow, w = two_bone(sh, wrist[s], dm['ua'], dm['fa'], hint[s])
            j[f'hip{s}'], j[f'knee{s}'], j[f'ank{s}'] = hip, knee, ankle
            j[f'toe{s}'] = ankle + D(0, .15, -.05)
            j[f'sh{s}'], j[f'elb{s}'], j[f'wr{s}'], j[f'hdir{s}'] = sh, elbow, w, _n(hand[s])
        j['turned'] = side
        return j
    return joints


SPEC = dict(sex='m', pose='seat_relaxed', hair='none', top='tshirt', bottom='shorts')


def build(turn, wave):
    people.pose_joints = pose(turn, wave)
    mb, j, bones = people.build_person(SPEC, 0, True)
    return mb, j, bones


def bent(base, bones, there):
    """The points of `base` with every bone moved to its place in another posture."""
    moves = {}
    for name, (a, b) in bones.items():
        c, d = there[name]
        moves[name] = (a, c, (b - a).normalized().rotation_difference((d - c).normalized()))
    points = []
    for v, w in zip(base.v, base.vw):
        total, at = 0.0, Vector()
        for name, k in w.items():
            if name not in moves: continue
            a, c, q = moves[name]
            at += (c + q @ (v - a)) * k; total += k
        points.append(at / total if total > 1e-6 else v.copy())
    return points


NAMES = ['skin', 'hair', 'jersey', 'shorts', 'shoe', 'pupil', 'white', 'mouth', 'accent', 'dark', 'jersey', 'metal', 'mouth', 'brow']
COLOR = {'skin': 'e2ae8b', 'hair': '46321f', 'beard': '6b4630', 'jersey': 'ffffff', 'shorts': '1d1f24', 'shoe': 'f0efe8', 'pupil': '2a1d16', 'white': 'f6f4ee',
         'mouth': 'b4645a', 'accent': 'c03030', 'dark': '24272c', 'metal': 'b9bec2', 'brow': '4a3427', 'frame': '2b2f35', 'orange': 'fc6719', 'rubber': '17191c',
         'watch': '20242a', 'green': '35b46a', 'blue': '2d7fe0', 'yellow': 'f4c22c', 'red': 'd93a3a', 'grey': '7b8288', 'stripe': 'e9e9e4'}
colors = {k: tuple(int(v[i:i + 2], 16) / 255 for i in (0, 2, 4)) for k, v in COLOR.items()}


def split(mb, keep):
    """Part of the builder with the faces for which keep(bone weights of the first corner) holds."""
    part, index = MB(), {}
    for f, tag, smooth in zip(mb.f, mb.ft, mb.fs):
        if not keep(mb.vw[f[0]]): continue
        face = []
        for k in f:
            if k not in index:
                index[k] = len(part.v); part.v.append(mb.v[k].copy()); part.vw.append(mb.vw[k])
            face.append(index[k])
        part.f.append(face); part.ft.append(NAMES[tag]); part.fs.append(smooth)
    return part, index


def feet_on_pedals(mb, j):
    """people.py puts soles on the floor: lift every shoe to its ankle and tilt it with the pedal."""
    for s, name in ((1, 'foot.L'), (-1, 'foot.R')):
        ank = j[f'ank{s}']
        shoe = {k for face, tag in zip(mb.f, mb.ft) if tag in (people.SHOE, people.WHITE) for k in face if mb.vw[k] == {name: 1.0} and mb.v[k].z < .13}
        for k in shoe: mb.v[k].z += ank.z - .092
    return mb


# --- jersey: seen from the front on the left half of the sheet, from the back on the right -----------------
def shirt_art():
    S = 1024
    im = Image.new('RGB', (S * 2, S), (250, 250, 248)); d = ImageDraw.Draw(im)
    navy, star_y, star_r = (30, 32, 104), (250, 208, 44), (214, 62, 40)
    font = lambda size: ImageFont.truetype(str(HERE.parents[1] / 'fonts/Saira-BlackItalic.ttf'), size)

    def star(cx, cy, r, tilt=0.0):
        for col, off in ((star_r, r * .16), (star_y, 0)):
            d.polygon([(cx + off + math.cos(tilt - math.pi / 2 + k * math.pi / 5) * (r if k % 2 == 0 else r * .44), cy + off + math.sin(tilt - math.pi / 2 + k * math.pi / 5) * (r if k % 2 == 0 else r * .44)) for k in range(10)], fill=col)
    import random
    rnd = random.Random(4)
    for y in range(690, S):  # white fades into navy in dots, as on a real one from the nineties
        t = min(1, (y - 690) / 190)
        for x in range(0, S * 2, 5):
            if rnd.random() < t ** 1.4: d.rectangle([x, y, x + 4, y + 1], fill=navy)
    for ox in (0, S):
        for x, y, r, a in ((150, 812, 46, .2), (330, 900, 40, -.2), (512, 838, 44, .1), (700, 910, 44, .3), (868, 826, 46, -.15), (240, 985, 36, 0), (610, 990, 36, .2), (930, 960, 34, .1), (60, 930, 34, 0)): star(ox + x, y, r, a)
    # Front: a boar that jumps over a star, and the name of the town.
    sys.argv = ['x', '/tmp']
    P = lambda *q: [(262 + x * 4.1, 330 + y * 4.1 - (x - 60) * .8) for x, y in q]
    body, light = (86, 150, 190), (150, 202, 226)
    for a in ((22, 54, 2, 70), (32, 56, 14, 76), (82, 56, 104, 66), (92, 50, 116, 56)): d.line(P((a[0], a[1]), (a[2], a[3])), fill=(24, 26, 34), width=38); d.line(P((a[0], a[1]), (a[2], a[3])), fill=body, width=26)
    shape = ((8, 34), (14, 22), (30, 12), (52, 6), (72, 9), (86, 18), (96, 20), (100, 10), (105, 23), (113, 34), (122, 44), (118, 52), (104, 52), (94, 56), (84, 62), (60, 63), (34, 62), (20, 59), (9, 48))
    d.polygon(P(*shape), fill=body); d.line(P(*shape, shape[0]), fill=(24, 26, 34), width=9, joint='curve')
    d.polygon(P((26, 56), (60, 60), (86, 56), (70, 50), (40, 48)), fill=light)
    for x in range(26, 84, 9): d.polygon(P((x, 12), (x - 7, 0), (x + 7, 11)), fill=(24, 26, 34))
    d.ellipse([*P((99, 27))[0], *P((104, 33))[0]], fill=(250, 250, 248)); d.ellipse([*P((101, 28.5))[0], *P((103.4, 32))[0]], fill=(24, 26, 34))
    d.line(P((109, 50), (114, 41)), fill=(250, 250, 248), width=12)
    for x, y, r in ((226, 330, 34), (790, 318, 32), (300, 640, 26), (770, 610, 28)): star(x, y, r, .1)
    for i, (text, y, size, ink) in enumerate((('VILLERS', 232, 128, (66, 136, 204)), ('PRATTE', 622, 104, star_y))):
        f = font(size)
        for dx, dy, col in ((7, 7, navy), (0, 0, ink)): d.text((512 + dx, y + dy), text, font=f, fill=col, anchor='mm')
    # Back.
    f = font(150)
    for dx, dy, col in ((8, 8, navy), (0, 0, (66, 136, 204))): d.text((S + 512 + dx, 330 + dy), 'TIM', font=f, fill=col, anchor='mm')
    d.text((S + 512, 470), 'VÉLODROME', font=font(84), fill=navy, anchor='mm')
    im.resize((1024, 512), Image.LANCZOS).save(HERE / 'tim_shirt.png')


def dress(ob, j):
    """Project the shirt; sleeves and collar take the navy and the stars from materials."""
    me = ob.data
    slot = [m.name for m in me.materials].index('jersey')
    me.materials.append(make_mat('sleeve', tuple(v / 255 for v in (30, 32, 104)))); navy = len(me.materials) - 1
    me.materials.append(make_mat('trim', colors['yellow'])); trim = len(me.materials) - 1
    side, up = j['turned'], j['td']; front = _n(side.cross(up)); front = front if front.dot(D(0, 1, 0)) > 0 else -front
    # The hips point forward, the shoulders to the window: the drawing turns with them.
    hips = _n(Vector((1, 0, 0)) - up * up.x); ahead = _n(hips.cross(up)); ahead = ahead if ahead.dot(D(0, 1, 0)) > 0 else -ahead
    layer = me.uv_layers[0]
    for p in me.polygons:
        if p.material_index != slot: continue
        c = p.center
        t = max(0, min(1, (c - j['PELV']).dot(up) / .40))
        s_, f_ = _n(hips.lerp(side, t)), _n(ahead.lerp(front, t))
        for s in (1, -1):
            a, b = j[f'sh{s}'], j[f'elb{s}']
            q = (c - a).dot(b - a) / (b - a).length_squared
            if q > -.12 and (c - (a + (b - a) * q)).length < .095 and abs((c - j['UCHEST']).dot(side)) > .135:
                p.material_index = trim if .40 < q < .47 else navy
        if (c - j['UCHEST']).dot(up) > .035 and (c - j['NECK_T'].lerp(j['UCHEST'], .5)).length < .10: p.material_index = navy
        if p.material_index != slot: continue
        is_front = p.normal.dot(f_) > 0
        for li in p.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            x = (v - j['PELV']).dot(s_) - (j['PELV'] * 0).dot(s_)
            y = (v - j['PELV']).dot(up)
            u = .5 + x / .335 if is_front else .5 - x / .335  # his left is on the right for whoever looks at him
            u = max(.004, min(.996, u))
            layer.data[li].uv = ((u if is_front else 1 + u) * .5, max(.002, min(.998, (y + .05) / .475)))


def head_of(mb, j):
    """Receding short brown hair combed to one side, full reddish beard."""
    H, hd = mb, people.Head(mb, j, 0)
    H.vw = H.vw or []
    hair, beard = NAMES.index('hair'), len(NAMES)
    before = len(mb.f)
    people.shell(hd, [((0, .92, -.50), .16), ((0, 1, 0), -.42)], (1.05, 1.07, 1.06), people.HAIR)
    # Longer on top: a few broad locks, combed from his right to his left, a small quiff in front.
    for x, y, z, w, h, d, roll in ((-.42, .84, -.02, .30, .26, .70, .55), (-.12, .98, .02, .34, .24, .74, .22), (.22, .98, .02, .36, .25, .74, -.18), (.50, .82, -.04, .30, .24, .68, -.55),
                                   (.04, .885, .43, .60, .17, .26, .10), (.30, .95, .34, .34, .17, .30, -.20)):
        sphere(mb, hd.fp(x, y, z), (w * hd.R, h * hd.R, d * hd.R), people.HAIR, 'head', (14, 8), M=hd.M @ Matrix.Rotation(-roll, 3, 'Z'))
    first = len(mb.f)
    # The beard hugs the jaw from ear to ear; moustache above the mouth.
    for u, v, w, h, k in ((-1.55, -.10, .16, .24, .06), (-1.25, -.26, .20, .24, .07), (-.98, -.42, .22, .24, .08), (-.70, -.56, .24, .24, .09), (-.42, -.68, .24, .22, .10), (-.14, -.75, .24, .22, .11),
                          (.14, -.75, .24, .22, .11), (.42, -.68, .24, .22, .10), (.70, -.56, .24, .24, .09), (.98, -.42, .22, .24, .08), (1.25, -.26, .20, .24, .07), (1.55, -.10, .16, .24, .06),
                          (-.46, -.44, .16, .16, .07), (.46, -.44, .16, .16, .07), (0, -.56, .16, .09, .07), (-.24, -.56, .16, .12, .07), (.24, -.56, .16, .12, .07)):
        hd.decal(u, v, w, h, k, people.HAIR, lift=.0, segs=(10, 6))
    for s in (1, -1):
        hd.decal(s * .13, -.255, .145, .058, .055, people.HAIR, lift=.012, segs=(10, 6))
        hd.decal(s * .29, -.33, .06, .11, .05, people.HAIR, lift=.008, segs=(8, 5))
    for s in (1, -1): hd.line([(.15 * s, .255), (.27 * s, .30), (.41 * s, .265)], .034, people.BROW, lift=.02)
    hd.line([(-.13, -.375), (-.05, -.405), (.05, -.405), (.13, -.375)], .026, people.MOUTH, lift=.03)
    last = len(mb.f)
    return first, last


shirt_art()
base, j, bones = build(0, False)
is_head = lambda w: 'head' in w
for name in ('foot.L', 'foot.R'): assert name in bones, sorted(bones)
def posture(turn, wave):
    people.pose_joints = pose(turn, wave)
    joint = people.pose_joints(SPEC)
    return people.bone_segments(joint), joint
targets = [(('Trap%d' % k), posture(k * math.pi / 4, False)) for k in range(1, 8)] + [('Zwaai', posture(0, True))]
feet_on_pedals(base, j)
others = [(name, bent(base, bones, there[0])) for name, there in targets]
body, index = split(base, lambda w: not is_head(w))
ob = build_object(body, 'Tim', mode='materials', colors=colors)
dress(ob, j)
ob.shape_key_add(name='Basis')
for name, points in others:
    key = ob.shape_key_add(name=name)
    for old, new in index.items(): key.data[new].co = points[old]
# Head, apart.
part, _ = split(base, is_head)
tagged = MB(); tagged.v, tagged.f, tagged.fs, tagged.vw = part.v, part.f, part.fs, part.vw
tagged.ft = [NAMES.index(t) for t in part.ft]
first, last = head_of(tagged, j)
tagged.ft = ['beard' if first <= i < last and t == people.HAIR else NAMES[t] for i, t in enumerate(tagged.ft)]
pivot = j['NECK_T'] - j['nd'] * .02
for v in tagged.v: v -= pivot
head = build_object(tagged, 'TimHoofd', mode='materials', colors=colors); head.location = pivot
# Watch on the left wrist.
extra = MB()
arm = _n(j['wr1'] - j['elb1'])
torus(extra, j['wr1'] - arm * .02, arm, .037, .011, 'watch', None, 18, 6)
box(extra, j['wr1'] - arm * .02 + D(0, 0, .04), (.036, .04, .014), 'watch', None, bevel=.2)
build_object(extra, 'TimHorloge', mode='materials', colors=colors)

# --- the smart bike: one beam, a wheel-less trainer, a mast for the bars -------------------------------------------
bike = MB()
f = lambda y, z, x=0: D(x, y, z)
tube(bike, [f(-.62, .115), f(-.10, .235), f(.02, .30)], .040, 'frame', None, 14)
tube(bike, [f(.02, .30), f(.40, .40), f(.445, .52)], .036, 'frame', None, 14)
tube(bike, [f(.445, .40), f(.445, .98)], .030, 'frame', None, 14)
tube(bike, [f(-.085, .24), f(-.150, .60)], .034, 'frame', None, 14)
tube(bike, [f(-.150, .60), f(-.190, .945)], .021, 'grey', None, 12)
tube(bike, [f(.445, .60), f(.445, .74)], .034, 'orange', None, 14)
tube(bike, [f(-.128, .47), f(-.143, .56)], .038, 'orange', None, 14)
for x in (-.27, .27): tube(bike, [f(-.62, .04, x), f(-.62, .11, 0)], .024, 'rubber', None, 10)
for x in (-.24, .24): tube(bike, [f(.47, .03, x), f(.44, .40, 0)], .022, 'rubber', None, 10)
cyl(bike, f(-.56, .30, -.085), f(-.56, .30, .085), .155, 'dark', None, 32)
cyl(bike, f(-.56, .30, -.092), f(-.56, .30, .092), .11, 'grey', None, 28)
torus(bike, f(-.56, .30, .093), Vector((1, 0, 0)), .135, .008, 'orange', None, 28, 5)
torus(bike, f(-.56, .30, -.093), Vector((1, 0, 0)), .135, .008, 'orange', None, 28, 5)
tube(bike, [f(-.56, .14), f(-.62, .10)], .045, 'dark', None, 10)
cyl(bike, f(-.56, .30, -.115), f(-.56, .30, -.100), .042, 'metal', None, 20)
for dz in (.041, -.041): tube(bike, [f(-.56, .30 + dz, -.108), f(.02, .30 + dz * 2.1, -.108)], .006, 'metal', None, 6)
sphere(bike, SADDLE + D(0, -.06, .0), (.078, .10, .024), 'rubber', None, (16, 8))
sphere(bike, SADDLE + D(0, .07, .004), (.030, .13, .020), 'rubber', None, (14, 8))
tube(bike, [f(.445, .98), f(.47, 1.05)], .020, 'dark', None, 12)
tube(bike, [f(.47, 1.05, -.19), f(.47, 1.05, .19)], .016, 'rubber', None, 10)
for s in (1, -1):  # drops, hoods and the coloured buttons of the controllers
    tube(bike, [f(.47, 1.05, s * .19), f(.555, 1.045, s * .20), f(.585, .985, s * .20), f(.545, .925, s * .20), f(.47, .915, s * .20)], .015, 'rubber', None, 10)
    tube(bike, [f(.52, 1.055, s * .20), f(.60, 1.095, s * .20)], [.021, .017], 'dark', None, 10)
    for k, tint in enumerate(('green', 'blue', 'yellow', 'red') if s == -1 else ('grey',) * 4):
        sphere(bike, f(.535 + .016 * (k % 2), 1.088 + .016 * (k // 2), s * .186), (.0065,) * 3, tint, None, (8, 5))
box(bike, f(.40, 1.12), (.09, .014, .15), 'rubber', None, M=Matrix.Rotation(-.5, 3, 'X'), bevel=.12)
cyl(bike, f(.20, .47, -.03), f(.20, .47, .03), .001, 'grey', None, 6)
build_object(bike, 'ZwiftRide', mode='materials', colors=colors)
crank = MB()
cyl(crank, D(-.115, 0, 0), D(-.100, 0, 0), .098, 'dark', None, 30)
torus(crank, D(-.108, 0, 0), Vector((1, 0, 0)), .096, .006, 'metal', None, 30, 5)
cyl(crank, D(-.12, 0, 0), D(.12, 0, 0), .020, 'metal', None, 12)
for s in (1, -1):
    end = D(s * .125, 0, s * CRANK)
    tube(crank, [D(s * .122, 0, 0), end], [.017, .013], 'dark', None, 10)
c = build_object(crank, 'Crank', mode='materials', colors=colors); c.location = BB
pedal = MB(); box(pedal, D(0, 0, 0), (.09, .10, .022), 'rubber', None)
for s, name in ((1, 'PedaalL'), (-1, 'PedaalR')):
    q = build_object(pedal, name, mode='materials', colors=colors); q.location = BB + D(s * .17, 0, s * CRANK)
# Mat on the floor, bottle, towel over the bars.
room = MB()
box(room, D(0, -.05, .006), (1.05, 1.9, .012), 'dark', None)
build_object(room, 'Mat', mode='materials', colors=colors)

tex = bpy.data.images.load(str(HERE / 'tim_shirt.png'))
m = bpy.data.materials['jersey']; nt = m.node_tree
node = nt.nodes.new('ShaderNodeTexImage'); node.image = tex
nt.links.new(node.outputs['Color'], nt.nodes['Principled BSDF'].inputs['Base Color'])
bpy.ops.export_scene.gltf(filepath=str(OUT / 'tim.glb'), export_format='GLB', export_yup=True, export_normals=True, export_animations=False, export_morph=True, export_morph_normal=True, export_image_format='AUTO')
print('TIM', sum(len(o.data.vertices) for o in bpy.data.objects if o.type == 'MESH'), 'vertices')
