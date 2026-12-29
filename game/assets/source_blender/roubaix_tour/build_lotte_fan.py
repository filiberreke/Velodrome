"""The reporter of the mixed zone on her day off: cheering for Lotte Kopecky beside the road.

blender --background --python build_lotte_fan.py      (or python with the bpy module)

Runs crowd/build_journalist.py with other arms, so that both stay the same woman. The shape
key "Zwaai" holds the second pose; the game swings between the two while she jumps.
"""
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
CROWD = HERE.parent / 'crowd'
sys.path.insert(0, str(CROWD))
import bpy
import people
from vlib import D, two_bone

ORIGINAL = people.pose_joints
# side (1 = her left): wrist, hint for the elbow, direction of the hand
FIRST = {-1: (D(-.40, .08, 1.86), D(-.9, -.1, -.3), D(-.35, .1, 1)), 1: (D(.20, .12, 1.90), D(.9, -.1, -.3), D(-.05, .1, 1))}
SECOND = {-1: (D(-.13, .20, 1.90), D(-.9, -.1, -.3), D(.45, .15, 1)), 1: (D(.44, .14, 1.70), D(.9, -.2, -.4), D(.3, .1, 1))}
hands = []


def fan(arms):
    def pose(spec):
        joints = ORIGINAL(spec)
        for side, (wrist, hint, hand) in arms.items():
            elbow, wrist = two_bone(joints[f'sh{side}'], wrist, joints['dm']['ua'], joints['dm']['fa'], hint)
            joints[f'elb{side}'], joints[f'wr{side}'], joints[f'hdir{side}'] = elbow, wrist, hand.normalized()
        hands.append((joints['wr-1'].copy(), joints['hdir-1'].copy()))
        return joints
    return pose


def second_pose(body, spec, stretch_hair):
    """Same woman, same number of points, other arms."""
    people.pose_joints = fan(SECOND)
    mb, joints, _ = people.build_person(spec, 0)
    stretch_hair(mb, joints['HEAD_C'])
    body.shape_key_add(name='Basis')
    key = body.shape_key_add(name='Zwaai')
    for point, target in zip(key.data, mb.v): point.co = target


def flag(make_mat, srgb):
    """Little Belgian flag in her right hand, in both poses."""
    def shape(wrist, hand):
        grip = wrist + hand * .07
        across = hand.cross(D(0, 1, 0)).normalized()
        points, faces, tint = [], [], []

        def sheet(a, b, c, d, color):
            for corners in ((a, b, c, d), (d, c, b, a)):
                faces.append(tuple(range(len(points), len(points) + 4)))
                points.extend(corners)
                tint.append(color)
        low, high = grip - hand * .10, grip + hand * .62
        for u in (across, D(0, 1, 0)): sheet(low - u * .008, low + u * .008, high + u * .008, high - u * .008, 'stick')
        for i, color in enumerate(('black', 'yellow', 'red')):
            a, b = i * .15, (i + 1) * .15
            wave = lambda t: D(0, 1, 0) * .035 * (1 if t > .1 and t < .4 else 0)
            sheet(high + across * a - hand * .30 + wave(a), high + across * b - hand * .30 + wave(b), high + across * b + wave(b), high + across * a + wave(a), color)
        return points, faces, tint
    first, second = shape(*hands[0]), shape(*hands[1])
    mesh = bpy.data.meshes.new('Vlaggetje')
    mesh.from_pydata([tuple(p) for p in first[0]], [], first[1])
    names = ['stick', 'black', 'yellow', 'red']
    for name, color in zip(names, ('d8cdb4', '17181b', 'fbd116', 'dc2430')): mesh.materials.append(make_mat('flag_' + name, srgb(color)))
    for face, name in zip(mesh.polygons, first[2]): face.material_index = names.index(name)
    item = bpy.data.objects.new('Vlaggetje', mesh)
    bpy.context.scene.collection.objects.link(item)
    item.shape_key_add(name='Basis')
    key = item.shape_key_add(name='Zwaai')
    for point, target in zip(key.data, second[0]): point.co = target


source = (CROWD / 'build_journalist.py').read_text(encoding='utf-8')


def change(old, new):
    global source
    assert source.count(old) == 1, 'build_journalist.py has changed: ' + old
    source = source.replace(old, new)


change("people.pose_joints = interview_pose", "people.pose_joints = FAN")
change("""hair_vertices = {index for face, tag in zip(mb.f, mb.ft) if tag == HAIR for index in face}
for index in hair_vertices:
    point = mb.v[index]
""", """hair_vertices = {index for face, tag in zip(mb.f, mb.ft) if tag == HAIR for index in face}
def stretch_hair(mb, head):
  for index in hair_vertices:
    point = mb.v[index]
""")
change("\npalette = {", "\nstretch_hair(mb, head)\npalette = {")
change("mesh = body.data\nbm = bmesh.new()", "SECOND_POSE(body, spec, stretch_hair)\nmesh = body.data\nbm = bmesh.new()")
change("out=HERE.parents[1]/'people'", "FLAG(make_mat, srgb)\nout=HERE.parents[1]/'roubaix_tour'")
change("out/'journaliste_regenboog.glb'", "out/'lotte_fan.glb'")
change("export_apply=True", "export_morph=True,export_morph_normal=True")
exec(compile(source, str(CROWD / 'build_journalist.py'), 'exec'), {'__file__': str(CROWD / 'build_journalist.py'), '__name__': 'fan', 'FAN': fan(FIRST), 'SECOND_POSE': second_pose, 'FLAG': flag})
