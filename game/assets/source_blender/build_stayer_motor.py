"""Velodrome 250 - stayer motor (zware gangmakersmotor met rol) + staande gangmaker.

Zelfde opzet als derny_pilot.glb: Blender -Y = voorkant, Z = boven, cartoonproporties,
eenvoudige PBR-materialen, rig met root/hips/.../wheel.F/wheel.R, vier clips van 25 frames
(24 fps) die als gebaren te gebruiken zijn.

Gebruik (vanuit game/assets/source_blender):
  blender --background --python build_stayer_motor.py -- --out ../stayer/stayer_pilot.glb [--number 5] [--name "René"] [--blend stayer_pilot.blend]
of met bpy als module:
  python build_stayer_motor.py -- --out ...
Invoer in stayer/: rugnummers stayer_bib_1..8.png, Archivo Black (SIL OFL). De huidtextuur
stayer/stayer_pilot_skin.png wordt door het script zelf gegenereerd.
Het truitje SP_Jersey gebruikt de UV-v1 indeling van make_national_kits.py: elke
national_kits/<id>/skinsuit.png past erop (stayer_visual.gd set_country_kit).
"""
import bpy, bmesh, math, sys, os, argparse
from mathutils import Vector, Matrix, Quaternion, Euler
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ap = argparse.ArgumentParser()
ap.add_argument("--out", default="stayer_pilot.glb")
ap.add_argument("--blend", default="")
ap.add_argument("--number", type=int, default=5)
ap.add_argument("--name", default="René")
ap.add_argument("--font", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "stayer", "ArchivoBlack-Regular.ttf"))
ap.add_argument("--texdir", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "stayer"))
ARGS = ap.parse_args(argv)

bpy.ops.wm.read_factory_settings(use_empty=True)
SC = bpy.context.scene
SC.render.fps = 24
COL = SC.collection
TAU = math.tau
V = Vector

# ---------------------------------------------------------------- materials
MATS = {}
def mat(name, color, rough=0.5, metal=0.0, image=None, emit=None):
    if name in MATS: return MATS[name]
    m = bpy.data.materials.new(name)
    if not m.node_tree: m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1.0)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    if image:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(image); t.image.name = os.path.splitext(os.path.basename(image))[0]
        m.node_tree.links.new(t.outputs["Color"], p.inputs["Base Color"])
    MATS[name] = m
    return m

# Palette in the derny's register (linear values)
M = dict(
    chrome=mat("Chrome", (0.791, 0.807, 0.839), 0.08, 1.0),
    alu=mat("Engine_Alu", (0.479, 0.503, 0.546), 0.35, 1.0),
    fins=mat("Engine_Fins", (0.024, 0.025, 0.03), 0.45, 0.6),
    black=mat("Stayer_Black", (0.009, 0.009, 0.01), 0.35),
    steel=mat("Chain_Steel", (0.091, 0.098, 0.112), 0.35, 1.0),
    rubber=mat("Tire_Rubber", (0.014, 0.014, 0.015), 0.7),
    grip=mat("Grip_Rubber", (0.007, 0.007, 0.007), 0.6),
    tank=mat("Stayer_Tank_Red", (0.62, 0.035, 0.02), 0.18),
    stripe=mat("Stayer_Stripe_Cream", (0.847, 0.761, 0.565), 0.25),
    roller=mat("Roller_Alu", (0.62, 0.64, 0.67), 0.28, 1.0),
    plate=mat("Footplate_Red", (0.5, 0.04, 0.025), 0.35),
    reflector=mat("Reflector_Orange", (0.871, 0.195, 0.01), 0.2),
    lamp=mat("Lamp_Glass", (0.85, 0.82, 0.7), 0.05),
    # pilot
    skin=mat("Skin_Tan", (0.52, 0.255, 0.135), 0.45),
    skin_face=None,
    skin_dark=mat("Smile_Crease", (0.33, 0.135, 0.07), 0.55),
    lips=mat("Lips_Tan", (0.42, 0.16, 0.10), 0.4),
    teeth=mat("Teeth", (0.86, 0.84, 0.78), 0.25),
    mouth=mat("Mouth_Inner", (0.068, 0.012, 0.014), 0.5),
    brow=mat("Brow_Dark", (0.012, 0.009, 0.008), 0.7),
    hair=mat("Hair_Grey", (0.07, 0.064, 0.058), 0.6),
    frame_g=mat("Glasses_Frame_Clear", (0.15, 0.11, 0.12), 0.18),
    lens=mat("Glasses_Lens_Dark", (0.008, 0.008, 0.01), 0.04, 0.35),
    helmet=mat("Helmet_Black", (0.006, 0.006, 0.007), 0.2),
    name=mat("Helmet_Name", (0.86, 0.86, 0.84), 0.3),
    helmet_trim=mat("Helmet_Leather", (0.02, 0.012, 0.008), 0.5),
    suit=mat("Suit_Black", (0.012, 0.012, 0.014), 0.55),
    jersey=mat("Pilot_Jersey_kit", (0.012, 0.012, 0.014), 0.55),
    piping=mat("Suit_Piping", (0.8, 0.8, 0.78), 0.5),
    glove=mat("Glove_Leather", (0.012, 0.01, 0.009), 0.45),
    boot=mat("Boot_Leather", (0.014, 0.012, 0.011), 0.4),
    sole=mat("Boot_Sole", (0.01, 0.007, 0.006), 0.7),
    bib=mat("Bib_Fluo", (0.8, 0.8, 0.8), 0.7, image=os.path.join(ARGS.texdir, f"stayer_bib_{ARGS.number}.png")),
    bib_edge=mat("Bib_Edge", (0.55, 0.88, 0.03), 0.7),
)

# ---------------------------------------------------------------- mesh helpers
def new_obj(name, bm, material, bone, smooth=True, sharp=None):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); COL.objects.link(o)
    me.materials.append(material)
    if smooth: me.shade_smooth()
    if sharp: me.set_sharp_from_angle(angle=math.radians(sharp))
    if bone:
        vg = o.vertex_groups.new(name=bone); vg.add(range(len(me.vertices)), 1.0, 'REPLACE')
    return o

def xf(bm, mtx):
    bmesh.ops.transform(bm, matrix=mtx, verts=bm.verts)

def sphere(name, center, size, material, bone, rot=None, seg=24, rings=16):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    m = Matrix.Diagonal((*size, 1.0))
    if rot: m = rot.to_matrix().to_4x4() @ m
    xf(bm, Matrix.Translation(center) @ m)
    return new_obj(name, bm, material, bone)

def cyl(name, a, b, r1, material, bone, r2=None, seg=24, caps=True, sharp=40):
    a, b = V(a), V(b); d = b - a
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, segments=seg, radius1=r1, radius2=r1 if r2 is None else r2, depth=d.length)
    q = V((0, 0, 1)).rotation_difference(d.normalized())
    xf(bm, Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4())
    return new_obj(name, bm, material, bone, sharp=sharp)

def box(name, center, size, material, bone, rot=None, bevel=0.01, segs=3):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    xf(bm, Matrix.Diagonal((*size, 1.0)))
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:] + bm.verts[:], offset=bevel, segments=segs, affect='EDGES', profile=0.5)
    m = Matrix.Translation(center)
    if rot: m = m @ rot.to_matrix().to_4x4()
    xf(bm, m)
    return new_obj(name, bm, material, bone, sharp=50)

def torus(name, center, axis, R, r, material, bone, seg=48, sseg=12, arc=(0.0, TAU)):
    bm = bmesh.new(); rings = []
    a0, a1 = arc; full = abs(a1 - a0 - TAU) < 1e-6
    n = seg if full else seg + 1
    for i in range(n):
        t = a0 + (a1 - a0) * i / seg
        c = V((math.cos(t) * R, math.sin(t) * R, 0)); radial = V((math.cos(t), math.sin(t), 0))
        rings.append([bm.verts.new(c + radial * (r * math.cos(s / sseg * TAU)) + V((0, 0, r * math.sin(s / sseg * TAU)))) for s in range(sseg)])
    for i in range(len(rings) - (0 if full else 1)):
        A, B = rings[i], rings[(i + 1) % len(rings)]
        for s in range(sseg):
            bm.faces.new((A[s], A[(s + 1) % sseg], B[(s + 1) % sseg], B[s]))
    if not full:
        bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    q = V((0, 0, 1)).rotation_difference(V(axis).normalized())
    xf(bm, Matrix.Translation(center) @ q.to_matrix().to_4x4())
    return new_obj(name, bm, material, bone)

def tube(name, pts, r, material, bone, res=6, bevel_res=4, poly=False):
    cu = bpy.data.curves.new(name + "_c", 'CURVE'); cu.dimensions = '3D'
    cu.bevel_depth = r; cu.bevel_resolution = bevel_res; cu.use_fill_caps = True; cu.resolution_u = res
    if poly:
        sp = cu.splines.new('POLY'); sp.points.add(len(pts) - 1)
        for p, c in zip(sp.points, pts): p.co = (*c, 1)
    else:
        sp = cu.splines.new('BEZIER'); sp.bezier_points.add(len(pts) - 1)
        for p, c in zip(sp.bezier_points, pts):
            p.co = c; p.handle_left_type = p.handle_right_type = 'AUTO'
    co = bpy.data.objects.new(name + "_c", cu); COL.objects.link(co)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(co.evaluated_get(dg))
    bpy.data.objects.remove(co); bpy.data.curves.remove(cu)
    bm = bmesh.new(); bm.from_mesh(me); bpy.data.meshes.remove(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    return new_obj(name, bm, material, bone)

def loft(name, rings, material, bone, seg=32, cap=(True, True), subdiv=0):
    """rings: list of (center Vector, rx, ry, squareness) in an XY ellipse at height of center.z"""
    bm = bmesh.new(); loops = []
    for c, rx, ry, sq in rings:
        loop = []
        for i in range(seg):
            t = i / seg * TAU; ct, st = math.cos(t), math.sin(t)
            e = 2.0 / (2.0 + sq)
            x = math.copysign(abs(ct) ** e, ct) * rx; y = math.copysign(abs(st) ** e, st) * ry
            loop.append(bm.verts.new(V(c) + V((x, y, 0))))
        loops.append(loop)
    for A, B in zip(loops, loops[1:]):
        for i in range(seg):
            bm.faces.new((A[i], A[(i + 1) % seg], B[(i + 1) % seg], B[i]))
    if cap[0]: bm.faces.new(loops[0][::-1])
    if cap[1]: bm.faces.new(loops[-1])
    o = new_obj(name, bm, material, bone)
    if subdiv: bake_mod(o, "SUBSURF", levels=subdiv)
    return o

def bake_mod(o, kind, **kw):
    md = o.modifiers.new("m", kind)
    for k, v in kw.items(): setattr(md, k, v)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    o.modifiers.remove(md); old = o.data; o.data = me; bpy.data.meshes.remove(old)
    return o

def join(name, objs):
    objs = [o for o in objs if o]
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs):
        bpy.ops.object.join()
    objs[0].name = name; objs[0].data.name = name
    return objs[0]

def mirror_x(fn):
    """call fn(side_sign, suffix) for both sides"""
    return [fn(1, "L"), fn(-1, "R")]

# ================================================================ LAYOUT (metres)
WR = 0.318                      # wheel radius incl. tyre
FA = V((0, -0.72, WR))          # front axle
RA = V((0, 0.68, WR))           # rear axle
RAKE = math.radians(25)
FORK_DIR = V((0, math.sin(RAKE), math.cos(RAKE)))
CLAMP_LO = FA + FORK_DIR * 0.50
CLAMP_HI = FA + FORK_DIR * 0.64
ROLLER = V((0, 1.46, 0.36))     # stayer roller (rol) centre
ROLLER_HALF = 0.21
PEG_Y, PEG_Z = 0.30, 0.355

# rider joints (rest pose = riding pose)
HIP = V((0, 0.34, 1.045)); HIP_SIDE = 0.1
ANKLE = lambda s: V((s * 0.15, 0.315, 0.43))
KNEE = lambda s: V((s * 0.135, 0.235, 0.735))
CHEST = V((0, 0.36, 1.27)); NECK = V((0, 0.378, 1.48)); HEAD_C = V((0, 0.37, 1.675))
SHOULDER = lambda s: V((s * 0.175, 0.375, 1.425))
UPPER = lambda s: V((s * 0.25, 0.38, 1.405))
ELBOW = lambda s: V((s * 0.385, 0.28, 1.2))
WRIST = lambda s: V((s * 0.335, 0.02, 1.075))
GRIP_A = lambda s: V((s * 0.325, -0.035, 1.05))
GRIP_B = lambda s: V((s * 0.345, 0.095, 1.045))
GRIP_C = lambda s: (GRIP_A(s) + GRIP_B(s)) / 2

# ================================================================ BIKE
def wheel(tag, axle, bone, front):
    parts = []
    parts.append(torus(f"tyre{tag}", axle, (1, 0, 0), WR - 0.052, 0.052, M["rubber"], bone, seg=64, sseg=14))
    parts.append(torus(f"rim{tag}", axle, (1, 0, 0), WR - 0.105, 0.012, M["chrome"], bone, seg=64, sseg=8))
    parts.append(cyl(f"rimband{tag}", axle + V((-0.03, 0, 0)), axle + V((0.03, 0, 0)), WR - 0.1, M["alu"], bone, seg=64, caps=False))
    parts.append(cyl(f"hub{tag}", axle + V((-0.065, 0, 0)), axle + V((0.065, 0, 0)), 0.042, M["alu"], bone, seg=24))
    parts.append(cyl(f"hubcap{tag}", axle + V((-0.08, 0, 0)), axle + V((0.08, 0, 0)), 0.018, M["chrome"], bone, seg=16))
    for i in range(18):
        t = i / 18 * TAU; side = 1 if i % 2 else -1
        d = V((0, math.cos(t), math.sin(t)))
        parts.append(cyl(f"spoke{tag}{i}", axle + V((side * 0.05, 0, 0)) + d * 0.03, axle + V((side * 0.02, 0, 0)) + d * (WR - 0.115), 0.0035, M["chrome"], bone, seg=6, caps=False))
    if front:
        parts.append(cyl(f"disc{tag}", axle + V((0.07, 0, 0)), axle + V((0.078, 0, 0)), 0.15, M["steel"], bone, seg=48))
    else:
        parts.append(cyl(f"sprocket{tag}", axle + V((0.085, 0, 0)), axle + V((0.092, 0, 0)), 0.12, M["steel"], bone, seg=40))
    return join(f"ST_Wheel_{'Front' if front else 'Rear'}", parts)

def build_bike():
    R = "root"; out = {}
    out["wf"] = wheel("F", FA, "wheel.F", True)
    out["wr"] = wheel("R", RA, "wheel.R", False)
    # --- front end: chrome fork, black clamps, twin round pods (as in the reference photo)
    fp = []
    for s in (1, -1):
        fp.append(cyl("fork", FA + V((s * 0.085, 0, 0)), CLAMP_HI + V((s * 0.085, 0, 0.03)), 0.021, M["chrome"], R))
        fp.append(cyl("forkboot", FA + V((s * 0.085, 0, 0)) - FORK_DIR * 0.02, FA + V((s * 0.085, 0, 0)) + FORK_DIR * 0.2, 0.028, M["alu"], R))
    fp.append(cyl("axle", FA + V((-0.1, 0, 0)), FA + V((0.1, 0, 0)), 0.012, M["chrome"], R))
    for c in (CLAMP_LO, CLAMP_HI):
        fp.append(box("clamp", c, (0.24, 0.07, 0.03), M["black"], R, rot=Euler((-RAKE, 0, 0)), bevel=0.012))
    fp.append(torus("fender_f", FA, (1, 0, 0), WR + 0.03, 0.035, M["tank"], R, seg=40, sseg=10, arc=(math.radians(150), math.radians(265))))
    for s in (1, -1):
        c = CLAMP_HI + V((s * 0.075, -0.075, 0.075))
        fp.append(cyl("pod", c + V((0, 0.04, 0)), c + V((0, -0.035, 0)), 0.058, M["chrome"], R, r2=0.052, seg=32))
        fp.append(cyl("podface", c + V((0, -0.035, 0)), c + V((0, -0.04, 0)), 0.046, M["lamp"], R, seg=32))
        fp.append(cyl("podstem", c + V((0, 0.03, -0.02)), CLAMP_HI + V((s * 0.05, 0, 0.0)), 0.012, M["chrome"], R, seg=10))
    out["front"] = join("ST_FrontEnd", fp)
    # --- stayer bars: high chrome loops swept back to the standing pilot (tiller bars)
    hb = []
    for s in (1, -1):
        hb.append(tube("bar", [CLAMP_HI + V((s * 0.06, 0, 0.02)), V((s * 0.13, -0.38, 1.12)), V((s * 0.26, -0.26, 1.15)),
                              V((s * 0.32, -0.12, 1.09)), GRIP_A(s)], 0.0135, M["chrome"], R, res=10))
        hb.append(tube("barlow", [CLAMP_HI + V((s * 0.05, 0.01, -0.01)), V((s * 0.2, -0.32, 0.98)), V((s * 0.3, -0.16, 1.0)), GRIP_A(s) + V((0, 0.0, -0.01))], 0.011, M["chrome"], R, res=10))
        hb.append(cyl("grip", GRIP_A(s), GRIP_B(s), 0.02, M["grip"], R, seg=16))
        hb.append(cyl("gripend", GRIP_B(s), GRIP_B(s) + (GRIP_B(s) - GRIP_A(s)).normalized() * 0.012, 0.022, M["chrome"], R, seg=16))
        hb.append(cyl("lever", GRIP_A(s) + V((0, 0.0, 0.01)), GRIP_A(s) + V((s * 0.02, 0.12, -0.012)), 0.0055, M["alu"], R, seg=8))
    hb.append(tube("crossbar", [V((0.2, -0.33, 1.13)), V((0, -0.35, 1.145)), V((-0.2, -0.33, 1.13))], 0.011, M["chrome"], R))
    out["bars"] = join("ST_Handlebars", hb)
    # --- tank: big red teardrop with cream pinstripe and chrome cap
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=24, radius=1.0)
    for v in bm.verts:
        x, y, z = v.co
        y2 = y * 0.27 - 0.2                                     # length 0.54
        taper = 1.0 - 0.35 * max(0.0, y) ** 1.5                 # narrower at the back
        knee = 1.0 - 0.18 * max(0.0, -z) * max(0.0, y + 0.2)    # knee cut-outs low at the back
        v.co = V((x * 0.165 * taper * knee, y2, 0.875 + z * 0.115 * (1.0 - 0.25 * max(0, y)) + 0.02 * (1 - y * y)))
    tank = new_obj("ST_Tank", bm, M["tank"], R)
    bvh = BVHTree.FromObject(tank, bpy.context.evaluated_depsgraph_get())
    stripe = []
    for s in (1, -1):
        pts = []
        for i in range(13):
            y = -0.4 + 0.4 * i / 12; z = 0.87 - 0.02 * math.sin(i / 12 * math.pi)
            hit = bvh.ray_cast(V((s * 0.4, y, z)), V((-s, 0, 0)))
            if hit[0]: pts.append(hit[0] + hit[1] * 0.002)
        stripe.append(tube("pin", pts, 0.006, M["stripe"], R, res=4, bevel_res=2))
    stripe.append(cyl("cap", V((0, -0.24, 0.985)), V((0, -0.24, 1.0)), 0.04, M["chrome"], R, seg=24))
    out["tank"] = join("ST_Tank", [tank] + stripe)
    # --- engine: black crankcase, finned upright cylinder, alu covers
    en = []
    en.append(box("crankcase", V((0, -0.13, 0.42)), (0.26, 0.46, 0.27), M["black"], R, bevel=0.05, segs=4))
    for s in (1, -1):
        en.append(cyl("cover", V((s * 0.13, -0.2, 0.42)), V((s * 0.155, -0.2, 0.42)), 0.1, M["alu"], R, r2=0.09, seg=32))
        en.append(cyl("cover2", V((s * 0.13, 0.0, 0.40)), V((s * 0.15, 0.0, 0.40)), 0.07, M["alu"], R, r2=0.062, seg=28))
    cyl_base = V((0, -0.2, 0.55)); cdir = V((0, -math.sin(math.radians(18)), math.cos(math.radians(18))))
    en.append(cyl("barrel", cyl_base, cyl_base + cdir * 0.26, 0.075, M["alu"], R, seg=28))
    for i in range(8):
        c = cyl_base + cdir * (0.03 + i * 0.03)
        en.append(box("fin", c, (0.24, 0.2, 0.012), M["fins"], R, rot=Euler((-math.radians(18), 0, 0)), bevel=0.004, segs=1))
    en.append(box("head", cyl_base + cdir * 0.28, (0.2, 0.18, 0.06), M["alu"], R, rot=Euler((-math.radians(18), 0, 0)), bevel=0.02))
    en.append(cyl("carb", V((0, -0.06, 0.68)), V((0.0, 0.04, 0.66)), 0.035, M["alu"], R, seg=20))
    en.append(cyl("filter", V((0, 0.04, 0.66)), V((0.0, 0.1, 0.65)), 0.05, M["black"], R, seg=24))
    out["engine"] = join("ST_Engine", en)
    # --- exhaust: twin chrome pipes down the right side to megaphones
    ex = []
    ports = cyl_base + cdir * 0.18 + V((0, -0.08, 0))
    for k, dz in enumerate((0.0, 0.055)):
        p = [ports + V((-0.03 - 0.03 * k, 0, 0)), ports + V((-0.1 - 0.02 * k, -0.07, -0.12)), V((-0.19 - 0.02 * k, -0.3, 0.26 + dz)),
             V((-0.2 - 0.02 * k, 0.05, 0.22 + dz)), V((-0.2 - 0.02 * k, 0.42, 0.25 + dz))]
        ex.append(tube("pipe", p, 0.019, M["chrome"], R, res=10))
        e = V((-0.2 - 0.02 * k, 0.42, 0.25 + dz))
        ex.append(cyl("mega", e, e + V((0, 0.36, 0.035)), 0.022, M["chrome"], R, r2=0.045, seg=24))
    out["exhaust"] = join("ST_Exhaust", ex)
    # --- frame (black tubes), rear subframe, fender, chain, footplates
    fr = []
    head_lo, head_hi = CLAMP_LO + FORK_DIR * 0.02, CLAMP_HI - FORK_DIR * 0.02
    fr.append(cyl("steerhead", head_lo, head_hi, 0.035, M["black"], R, seg=24))
    for s in (1, -1):
        x = s * 0.075
        fr.append(tube("top", [head_hi + V((x * 0.4, 0.02, -0.02)), V((x, -0.15, 0.77)), V((x, 0.12, 0.74)), V((x, 0.55, 0.66)), V((x * 1.3, 0.83, 0.6))], 0.016, M["black"], R, poly=True))
        fr.append(tube("down", [head_lo + V((x * 0.4, 0.0, 0.0)), V((x, -0.42, 0.45)), V((x, -0.36, 0.2)), V((x, -0.25, 0.155)), V((x, 0.12, 0.17)), V((x, 0.2, 0.3)), V((x, 0.12, 0.74))], 0.016, M["black"], R, res=8))
        fr.append(tube("swing", [V((x * 1.3, 0.2, 0.32)), RA + V((s * 0.105, 0, 0))], 0.02, M["black"], R, poly=True))
        fr.append(cyl("shock", RA + V((s * 0.105, -0.12, 0.03)), V((s * 0.11, 0.6, 0.64)), 0.018, M["chrome"], R, seg=12))
        fr.append(cyl("spring", RA + V((s * 0.105, -0.1, 0.1)), V((s * 0.11, 0.61, 0.56)), 0.03, M["tank"], R, seg=16))
        fr.append(cyl("peg", V((s * 0.11, PEG_Y, PEG_Z - 0.03)), V((s * 0.23, PEG_Y, PEG_Z - 0.03)), 0.015, M["black"], R, seg=12))
        # red footplate + toe guard (as in the photo)
        fr.append(box("footplate", V((s * 0.165, PEG_Y - 0.02, PEG_Z - 0.012)), (0.11, 0.3, 0.012), M["plate"], R, bevel=0.004, segs=1))
        fr.append(box("toeguard", V((s * 0.17, PEG_Y - 0.17, PEG_Z + 0.04)), (0.09, 0.012, 0.11), M["plate"], R, rot=Euler((math.radians(-25), 0, 0)), bevel=0.004, segs=1))
    fr.append(cyl("rear_axle", RA + V((-0.12, 0, 0)), RA + V((0.12, 0, 0)), 0.012, M["chrome"], R))
    fr.append(torus("fender_r", RA, (1, 0, 0), WR + 0.03, 0.04, M["black"], R, seg=40, sseg=10, arc=(math.radians(75), math.radians(200))))
    fr.append(cyl("front_sprocket", V((0.1, 0.08, 0.36)), V((0.11, 0.08, 0.36)), 0.05, M["steel"], R, seg=24))
    fr.append(tube("chain", [V((0.1, 0.08, 0.41)), RA + V((0.1, 0, 0.12)), RA + V((0.1, 0.13, 0.0)), RA + V((0.1, 0, -0.12)), V((0.1, 0.08, 0.31)), V((0.1, 0.03, 0.36)), V((0.1, 0.08, 0.41))], 0.007, M["steel"], R, res=6, bevel_res=2))
    fr.append(cyl("reflector", V((0, 0.99, 0.62)), V((0, 1.0, 0.62)), 0.03, M["reflector"], R, seg=16))
    out["frame"] = join("ST_Frame", fr)
    # --- roller rack (ladder frame behind the rear wheel) + the roller itself
    rk = []
    for s in (1, -1):
        x = s * 0.2
        rk.append(tube("rail", [V((s * 0.13, 0.2, 0.31)), V((x, 0.5, 0.33)), V((x, 1.42, ROLLER.z))], 0.013, M["black"], R, poly=True))
        rk.append(tube("strut", [V((s * 0.1, 0.8, 0.62)), V((x, 1.42, ROLLER.z + 0.005))], 0.011, M["black"], R, poly=True))
        rk.append(tube("strut2", [V((s * 0.11, 0.55, 0.64)), V((s * 0.13, 0.85, 0.62)), V((s * 0.1, 0.8, 0.62))], 0.011, M["black"], R, poly=True))
        rk.append(box("bracket", V((s * (ROLLER_HALF + 0.012), ROLLER.y - 0.02, ROLLER.z)), (0.012, 0.09, 0.07), M["black"], R, bevel=0.004, segs=2))
    for y in (0.95, 1.18, 1.38):
        rk.append(cyl("rung", V((-0.2, y, 0.345)), V((0.2, y, 0.345)), 0.01, M["black"], R, seg=10))
    out["rack"] = join("ST_RollerRack", rk)
    ro = [cyl("roller", ROLLER + V((-ROLLER_HALF, 0, 0)), ROLLER + V((ROLLER_HALF, 0, 0)), 0.042, M["roller"], "roller", seg=32)]
    for s in (1, -1):
        ro.append(cyl("rollercap", ROLLER + V((s * (ROLLER_HALF - 0.01), 0, 0)), ROLLER + V((s * (ROLLER_HALF + 0.004), 0, 0)), 0.048, M["black"], "roller", seg=32))
    out["roller"] = join("ST_Roller", ro)
    return out

# ================================================================ PILOT
HR = 0.175   # head radius: still a big derny-style head, but adult proportions
def smoothstep_(x, a, b):
    t = max(0.0, min(1.0, (x - a) / (b - a))); return t * t * (3 - 2 * t)
def g(x, mu, sig): return math.exp(-((x - mu) / sig) ** 2)
MOUTH_HALF = 0.4
def mouth_line(t): return -0.48 + 0.1 * t * t          # smiling mouth line (param space)

FOLD = [(0.16, -0.2), (0.34, -0.3), (0.48, -0.42), (0.49, -0.6)]
def fold_dist(au, w):
    best = 9.0
    for (x0, y0), (x1, y1) in zip(FOLD, FOLD[1:]):
        dx, dy = x1 - x0, y1 - y0
        t = max(0.0, min(1.0, ((au - x0) * dx + (w - y0) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(au - x0 - t * dx, w - y0 - t * dy))
    return best

def head_shape(p):
    """Unit-sphere point -> head surface (relative to HEAD_C), after the reference photos:
    broad full face, round heavy jaw with a slight double chin, straight strong nose, full cheeks,
    small closed-lip smile."""
    u, v, w = p.x, -p.y, p.z
    fwd = max(0.0, v); au = abs(u)
    x, y, z = u * (0.87 - 0.02 * max(0.0, -w)), v * 0.98, w * 1.1
    if v > 0: y -= 0.10 * v ** 3                              # flatter face front
    if w < 0:
        z += 0.12 * w * fwd ** 1.2
        x *= 1.0 - 0.05 * (-w) ** 2.5                        # broad, round jaw
    x *= 1.0 + 0.06 * g(w, -0.5, 0.2) * g(v, 0.0, 0.6)        # jowls
    y += 0.04 * g(u, 0, 0.55) * g(w, 0.19, 0.07) * fwd        # brow ridge
    y -= 0.07 * (g(u, 0.33, 0.15) + g(u, -0.33, 0.15)) * g(w, 0.04, 0.09) * fwd   # deep-set eyes
    cb = (g(u, 0.52, 0.16) + g(u, -0.52, 0.16)) * g(w, -0.1, 0.14) * fwd
    y += 0.04 * cb; x *= 1.0 + 0.04 * g(w, -0.12, 0.22)       # cheekbones
    if -0.34 < w < 0.2:                                       # straight, strong nose
        if w > -0.25:
            s = (0.2 - w) / 0.45
            amp = 0.04 + 0.21 * s ** 1.6
        else:
            s = 1.0; amp = 0.25 * (1 - ((-0.25 - w) / 0.09)) ** 1.5
        y += amp * g(u, 0, 0.06 + 0.08 * s)
    y += 0.055 * (g(u, 0.135, 0.05) + g(u, -0.135, 0.05)) * g(w, -0.25, 0.045)   # nostril wings
    y += 0.045 * (g(u, 0.45, 0.18) + g(u, -0.45, 0.18)) * g(w, -0.24, 0.18) * fwd  # full cheeks
    y -= 0.028 * g(fold_dist(au, w), 0, 0.03) * fwd            # smile folds
    t = u / MOUTH_HALF; ml = mouth_line(min(abs(t), 1.15))
    taper = math.exp(-(max(abs(t) - 0.85, 0) / 0.12) ** 2)
    y += 0.02 * g(w, ml + 0.045, 0.026) * taper                # upper lip
    y += 0.026 * g(w, ml - 0.09, 0.032) * taper                # lower lip
    y -= 0.03 * g(w, ml - 0.02, 0.03) * taper
    y += 0.05 * g(u, 0, 0.3) * g(w, -0.8, 0.12) * fwd         # rounded chin
    y -= 0.014 * g(u, 0, 0.3) * g(w, -0.66, 0.05) * fwd
    y += 0.05 * g(w, -0.93, 0.07) * g(u, 0, 0.45) * g(v, 0.35, 0.3)   # slight double chin
    return V((x, -y, z)) * HR

def sphere_dir(u, w):
    r = u * u + w * w
    if r > 0.999: k = math.sqrt(0.999 / r); u, w = u * k, w * k
    return V((u, -math.sqrt(max(0.0, 1 - u * u - w * w)), w))

def skin_texture(path, size=1024):
    """Tan skin, stubble on jaw/chin/upper lip, warmer cheeks, lip colour. Same param space as head_shape."""
    import numpy as np
    n = size
    vv, uu = np.meshgrid((np.arange(n) + 0.5) / n, (np.arange(n) + 0.5) / n, indexing='ij')   # vv: row from bottom
    theta = (uu - 0.5) * TAU; w = np.sin((vv - 0.5) * math.pi)
    c = np.sqrt(np.clip(1 - w * w, 0, 1)); u = np.sin(theta) * c; v = np.cos(theta) * c
    G = lambda x, m, s: np.exp(-((x - m) / s) ** 2)
    base = np.array([191, 139, 103], float) / 255
    img = np.ones((n, n, 3)) * base
    fwd = np.clip(v, 0, 1)
    stub = np.clip(G(w, -0.74, 0.22) * np.clip(v + 0.6, 0, 1) * (0.45 + 0.55 * np.clip(fwd * 1.4, 0, 1)), 0, 1)
    stub += G(w, -0.37, 0.035) * G(u, 0, 0.22) * fwd          # upper lip
    stub += G(np.abs(u), 0.8, 0.14) * G(w, -0.3, 0.28) * np.clip(v + 0.6, 0, 1) * 0.7  # jaw sides
    t = np.clip(np.abs(u) / MOUTH_HALF, 0, 1.15); ml = -0.48 + 0.1 * t * t
    lip = (G(w, ml + 0.04, 0.02) + G(w, ml - 0.085, 0.028)) * np.exp(-(np.maximum(np.abs(u) / MOUTH_HALF - 0.85, 0) / 0.1) ** 2) * fwd
    stub *= (1 - np.clip(lip * 1.5, 0, 1))
    rng = np.random.default_rng(7); speck = rng.random((n, n))
    au_ = np.abs(u)
    w_top = -0.33 + 0.29 * np.clip((au_ - 0.5) / 0.38, 0, 1) ** 2 * (3 - 2 * np.clip((au_ - 0.5) / 0.38, 0, 1))
    beard = 1.0 / (1.0 + np.exp(-(w_top - w) / 0.025)) * np.clip((v - 0.12) / 0.14, 0, 1)
    beard = np.maximum(beard, 0.9 * G(w, -0.355, 0.03) * G(u, 0, 0.3) * fwd)       # moustache stubble
    beard *= (1 - np.clip(lip * 1.6, 0, 1))
    stub = np.maximum(stub * 0.5, beard)
    stub_col = np.array([38, 32, 30], float) / 255
    a = np.clip(stub, 0, 1)[..., None] * (0.2 + 0.32 * speck[..., None] ** 1.5)
    img = img * (1 - a) + stub_col * a
    cheek = ((G(u, 0.5, 0.16) + G(u, -0.5, 0.16)) * G(w, -0.12, 0.14) * fwd)[..., None]
    cheek = cheek + (G(u, 0, 0.1) * G(w, -0.15, 0.12) * fwd)[..., None] * 0.7
    img = img * (1 - 0.3 * cheek) + np.array([205, 108, 88]) / 255 * 0.3 * cheek
    img = img * (1 - 0.55 * np.clip(lip, 0, 1)[..., None]) + np.array([150, 84, 70]) / 255 * 0.55 * np.clip(lip, 0, 1)[..., None]
    img *= (1 - 0.12 * (G(u, 0.0, 0.5) * G(w, 0.09, 0.1) * fwd))[..., None]   # shade under the glasses
    au = np.abs(u); d = np.full(au.shape, 9.0)
    for (x0, y0), (x1, y1) in zip(FOLD, FOLD[1:]):
        dx, dy = x1 - x0, y1 - y0
        tt = np.clip(((au - x0) * dx + (w - y0) * dy) / (dx * dx + dy * dy), 0, 1)
        d = np.minimum(d, np.hypot(au - x0 - tt * dx, w - y0 - tt * dy))
    fold = G(d, 0, 0.02) * fwd
    img *= (1 - 0.25 * fold)[..., None]                                            # smile folds
    img *= (1 - 0.1 * G(w, -0.66, 0.04) * G(u, 0, 0.25) * fwd)[..., None]          # under the lower lip
    im = bpy.data.images.new("stayer_pilot_skin", n, n)
    rgba = np.concatenate([img, np.ones((n, n, 1))], axis=2).astype(np.float32)
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw = path; im.file_format = 'PNG'; im.save()
    bpy.data.images.remove(im)

def build_head():
    out = {}
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=128, v_segments=96, radius=1.0)
    uvl = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        us = []
        for l in f.loops:
            p = l.vert.co
            us.append([0.5 + math.atan2(p.x, -p.y) / TAU, 0.5 + math.asin(max(-1, min(1, p.z))) / math.pi])
        if max(a[0] for a in us) - min(a[0] for a in us) > 0.5:
            for a in us:
                if a[0] < 0.5: a[0] += 1.0
        for l, a in zip(f.loops, us): l[uvl].uv = a
    for v in bm.verts: v.co = head_shape(v.co)
    xf(bm, Matrix.Translation(HEAD_C))
    head = new_obj("SP_Head", bm, M["skin_face"], "head")
    bvh = BVHTree.FromObject(head, bpy.context.evaluated_depsgraph_get())

    def on_face(u, w, off=0.0):
        p = HEAD_C + head_shape(sphere_dir(u, w))
        loc, nor, _, _ = bvh.find_nearest(p)
        return p + nor * off, nor

    def face_line(name, uw, r, material, off=0.0015, n=24, squash=None):
        pts = []
        for i in range(n + 1):
            t = i / n * (len(uw) - 1); k = min(int(t), len(uw) - 2); f = t - k
            p0 = V(uw[max(k - 1, 0)]); p1 = V(uw[k]); p2 = V(uw[k + 1]); p3 = V(uw[min(k + 2, len(uw) - 1)])
            q = 0.5 * ((2 * p1) + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (-p0 + 3 * p1 - 3 * p2 + p3) * f ** 3)
            pts.append(on_face(q.x, q.y, off)[0])
        return tube(name, pts, r, material, "head", poly=True, bevel_res=2)

    def surface_patch(name, fn_top, fn_bot, material, off, tn=40, sn=6):
        bm = bmesh.new(); grid = []
        for i in range(tn + 1):
            t = -1 + 2 * i / tn; row = []
            (u0, w0), (u1, w1) = fn_top(t), fn_bot(t)
            for j in range(sn + 1):
                s = j / sn
                row.append(bm.verts.new(on_face(u0 + (u1 - u0) * s, w0 + (w1 - w0) * s, off)[0]))
            grid.append(row)
        for i in range(tn):
            for j in range(sn):
                bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        return new_obj(name, bm, material, "head")

    # small closed-lip smile
    MH = MOUTH_HALF * 0.98
    top = lambda t: (MH * t, mouth_line(t) + 0.028 * (1 - t * t))
    bot = lambda t: (MH * t, mouth_line(t) - 0.07 * (1 - t * t))
    teeth_bot = lambda t: (MH * t * 0.95, mouth_line(t) - 0.035 * (1 - t * t))
    face = []
    face.append(surface_patch("mouth", top, bot, M["mouth"], 0.0012))
    face.append(surface_patch("teeth", lambda t: (MH * t * 0.93, mouth_line(t) + 0.024 * (1 - t * t)), teeth_bot, M["teeth"], 0.0024))
    for s in (1, -1):   # eyebrows just above the glasses
        b = face_line("brow", [(s * u, w) for u, w in ((0.07, 0.155), (0.25, 0.18), (0.45, 0.185), (0.63, 0.16))], 0.0125, M["brow"], off=0.004, n=18)
        b.scale = (1.0, 1.0, 1.0); face.append(b)
    for s in (1, -1):
        c, n = on_face(s * 0.075, -0.305, -0.004)
        face.append(sphere("nostril", c, (0.007, 0.006, 0.004), M["mouth"], "head", seg=12, rings=8))
    out["face"] = join("SP_Face", face)
    out["head"] = head
    # classic dark sunglasses: two rounded-rectangle lenses, thin metal frame
    gl = []; lens_objs = []
    LC, LA, LB, NSE = 0.35, 0.27, 0.15, 3.4
    def lens_pt(s, r, th):
        c, sn = math.cos(th), math.sin(th); e = 2.0 / NSE
        uu = s * LC + LA * r * math.copysign(abs(c) ** e, c) * (1 + 0.12 * max(0.0, sn) * (s * c > 0)) * (1 - 0.14 * max(0.0, -sn))
        ww = -0.035 + LB * r * math.copysign(abs(sn) ** e, sn)
        return uu, ww
    for s in (1, -1):
        bm = bmesh.new(); NR, NT = 6, 48
        ctr = bm.verts.new(on_face(s * LC, -0.035, 0.017)[0])
        rings = [[bm.verts.new(on_face(*lens_pt(s, r / NR, k / NT * TAU), 0.017)[0]) for k in range(NT)] for r in range(1, NR + 1)]
        for k in range(NT): bm.faces.new((ctr, rings[0][k], rings[0][(k + 1) % NT]))
        for A, B in zip(rings, rings[1:]):
            for k in range(NT): bm.faces.new((A[k], B[k], B[(k + 1) % NT], A[(k + 1) % NT]))
        rim = [v.co.copy() for v in rings[-1]]
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.0025)
        lens_objs.append(new_obj("lens", bm, M["lens"], "head"))
        gl.append(tube("rim", rim + [rim[0]], 0.0055, M["frame_g"], "head", poly=True, bevel_res=3))
        topbar = [rim[k] + V((0, -0.001, 0.002)) for k in range(len(rim)) if math.sin(k / len(rim) * TAU) > 0.25]
        gl.append(tube("topbar", topbar, 0.0072, M["frame_g"], "head", poly=True, bevel_res=3))
        outer = on_face(*lens_pt(s, 1.0, 0.25 if s > 0 else math.pi - 0.25), 0.017)[0]
        gl.append(tube("temple", [outer, HEAD_C + V((s * HR * 0.93, -0.02, 0.025)), HEAD_C + V((s * HR * 0.9, 0.06, 0.02))], 0.0052, M["frame_g"], "head", res=6, bevel_res=2))
    gl.append(face_line("bridge", [(-0.09, 0.075), (0.0, 0.09), (0.09, 0.075)], 0.0055, M["frame_g"], off=0.019, n=10))
    for s in (1, -1):
        gl.append(sphere("padarm", on_face(s * 0.1, -0.09, 0.012)[0], (0.004, 0.004, 0.008), M["frame_g"], "head", seg=8, rings=6))
    out["lenses"] = join("SP_Glasses_Lenses", lens_objs)
    out["glasses"] = join("SP_Glasses", gl)
    # helmet: closed open-face (jet) shell with a short peak, as in the photos: covers the back
    # and the sides down over the ears, open only for the face. No ear plates.
    K = HR / 0.205
    hm = []
    SX, SY, SZ, OY, OZ = 0.975, 1.03, 1.1, 0.012, 0.022
    def zb(a):                                   # lower edge (z/HR) per azimuth a (deg, 0 = front)
        a = abs(a)
        bottom = -0.42 - 0.2 * smoothstep_(a, 100, 170)
        return 0.37 + (bottom - 0.37) * smoothstep_(a, 52, 98)
    NA, NL = 128, 30
    bm = bmesh.new(); grid = []
    for i in range(NA):
        a = -180 + 360 * i / NA; ar = math.radians(a)
        el_b = math.asin(max(-0.99, min(0.99, (zb(a) * HR - OZ) / (SZ * HR))))
        row = []
        for j in range(1, NL + 1):
            el = math.pi / 2 - (math.pi / 2 - el_b) * j / NL
            row.append(bm.verts.new(V((math.sin(ar) * math.cos(el) * SX * HR, -math.cos(ar) * math.cos(el) * SY * HR + OY, math.sin(el) * SZ * HR + OZ))))
        grid.append(row)
    top = bm.verts.new(V((0, OY, SZ * HR + OZ)))
    for i in range(NA):
        A, B = grid[i], grid[(i + 1) % NA]
        bm.faces.new((top, B[0], A[0]))
        for j in range(NL - 1):
            bm.faces.new((A[j], B[j], B[j + 1], A[j + 1]))
    edge = [HEAD_C + grid[i][-1].co.copy() for i in range(NA)]
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=-0.011)
    xf(bm, Matrix.Translation(HEAD_C))
    hm.append(new_obj("shell", bm, M["helmet"], "head"))
    hm.append(tube("trim", edge + [edge[0]], 0.0075, M["helmet_trim"], "head", poly=True, bevel_res=3))
    bm = bmesh.new(); rows = []
    for i in range(25):
        a = math.radians(-52 + 104 * i / 24)
        r0 = HR * 0.985; r1 = r0 + 0.062 * math.cos(a * 0.95)
        rows.append([bm.verts.new(HEAD_C + V((math.sin(a) * r * 0.985, -math.cos(a) * r * 1.03 + 0.012, HR * 0.37 - 0.02 * (r - r0) / 0.06))) for r in (r0 - 0.012, r1)])
    for A, B in zip(rows, rows[1:]): bm.faces.new((A[0], B[0], B[1], A[1]))
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.007)
    hm.append(new_obj("peak", bm, M["helmet"], "head"))
    for s in (1, -1):
        a0 = edge[int(NA / 2 + s * NA * 100 / 360)] + V((0, 0, 0.004))
        p1, _ = on_face(s * 0.22, -0.9, 0.005)
        hm.append(tube("strap", [a0, a0 + V((-s * 0.008, -0.025, -0.035)), p1 + V((0, 0.02, -0.01)), V((0, p1.y + 0.035, p1.z - 0.018))], 0.0055, M["helmet_trim"], "head", res=8, bevel_res=2))
    a0 = edge[int(NA / 2 - NA * 96 / 360)] + V((0.004, -0.004, 0.012))
    m1 = on_face(-0.7, -0.4, 0.028)[0]; m2 = on_face(-0.5, -0.47, 0.02)[0]
    hm.append(tube("mic_boom", [a0, m1, m2], 0.0032, M["helmet_trim"], "head", res=10, bevel_res=2))
    hm.append(sphere("mic", m2 + V((0.004, -0.004, 0)), (0.011, 0.011, 0.011), M["helmet_trim"], "head", seg=14, rings=10))
    out["helmet"] = join("SP_Helmet", hm)
    if ARGS.name:
        # white block capitals directly on the back of the helmet
        cu = bpy.data.curves.new("name_txt", 'FONT'); cu.body = ARGS.name.upper()
        for fp in (ARGS.font, "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "C:/Windows/Fonts/arialbd.ttf"):
            if os.path.exists(fp): cu.font = bpy.data.fonts.load(fp); break
        cu.size = 0.038; cu.align_x = 'CENTER'; cu.align_y = 'CENTER'; cu.extrude = 0.0009
        to = bpy.data.objects.new("name_txt", cu); COL.objects.link(to)
        me = bpy.data.meshes.new_from_object(to.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(to); bpy.data.curves.remove(cu)
        tb = bmesh.new(); tb.from_mesh(me); bpy.data.meshes.remove(me)
        xs = [v.co.x for v in tb.verts]; ys = [v.co.y for v in tb.verts]
        tw = max(xs) - min(xs); th = max(ys) - min(ys)
        cx = (max(xs) + min(xs)) / 2; cyy = (max(ys) + min(ys)) / 2
        for v in tb.verts: v.co.x -= cx; v.co.y -= cyy
        PW, PH, PR = tw + 0.034, th + 0.016, 0.005
        ZC = 0.012
        def onto(x, y, lift):
            X = -x; Z = ZC + y
            r = 1 - (X / (SX * HR)) ** 2 - ((Z - OZ) / (SZ * HR)) ** 2
            return HEAD_C + V((X, OY + SY * HR * math.sqrt(max(0.0, r)) + lift, Z))
        for v in tb.verts:
            v.co = onto(v.co.x, v.co.y, 0.0013 + 0.0009 + v.co.z)
        out["name"] = new_obj("SP_Helmet_Name", tb, M["name"], "head", sharp=30)
    # short dark hair, greying a little: nape and sideburns under the helmet
    ha = []
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=1.0)
    kill = [v for v in bm.verts if v.co.y < 0.32 or v.co.z > 0.15 or v.co.z < -0.75 + 0.35 * max(0.0, -v.co.y + 0.1)]
    bmesh.ops.delete(bm, geom=kill, context='VERTS')
    for v in bm.verts: v.co = head_shape(v.co) * 1.03
    xf(bm, Matrix.Translation(HEAD_C))
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.005)
    ha.append(new_obj("nape", bm, M["hair"], "head"))
    out["hair"] = join("SP_Hair", ha)
    return out

# Heavier build (as in the photos): broad shoulders, solid chest, belly forward.
# (z, centre y, rx, ry back, ry front, squareness)
TORSO = [(0.965, 0.34, 0.172, 0.13, 0.13, 1.3), (1.04, 0.34, 0.186, 0.135, 0.165, 1.3), (1.12, 0.345, 0.19, 0.135, 0.18, 1.2),
         (1.21, 0.355, 0.195, 0.135, 0.165, 1.2), (1.30, 0.365, 0.205, 0.135, 0.15, 1.3), (1.38, 0.37, 0.212, 0.13, 0.14, 1.5),
         (1.44, 0.375, 0.2, 0.12, 0.125, 1.7), (1.485, 0.378, 0.15, 0.095, 0.095, 1.2), (1.51, 0.378, 0.085, 0.075, 0.075, 0.3)]

TORSO = [(z, cy, rx * 1.08, ryb * 1.05, ryf * (1.17 if z < 1.33 else 1.07), sq) for z, cy, rx, ryb, ryf, sq in TORSO]

def ring_pt(t, rx, ryb, ryf, sq):
    ct, st = math.cos(t), math.sin(t); e = 2.0 / (2.0 + sq)
    y = math.copysign(abs(st) ** e, st)
    return V((math.copysign(abs(ct) ** e, ct) * rx, y * (ryf if y < 0 else ryb), 0))

def torso_mesh(name, rings, material, bone, seg=48, grow=0.0, keep=None, uv_fn=None, solid=0.0):
    bm = bmesh.new(); grid = []
    uvl = bm.loops.layers.uv.new("UVMap") if uv_fn else None
    for z, cy, rx, ryb, ryf, sq in rings:
        grid.append([bm.verts.new(V((0, cy, z)) + ring_pt(i / seg * TAU, rx + grow, ryb + grow, ryf + grow, sq)) for i in range(seg)])
    for k in range(len(grid) - 1):
        for i in range(seg):
            if keep and not keep(k, (i + 0.5) / seg * TAU): continue
            f = bm.faces.new((grid[k][i], grid[k][(i + 1) % seg], grid[k + 1][(i + 1) % seg], grid[k + 1][i]))
            if uvl:
                for l in f.loops: l[uvl].uv = uv_fn(l.vert.co)
    if not keep:
        bm.faces.new(grid[0][::-1]); bm.faces.new(grid[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    if solid: bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=solid)
    o = new_obj(name, bm, material, bone)
    if not keep: bake_mod(o, "SUBSURF", levels=1)
    return o

KIT_REGIONS = {"torso": (.02, .52, .60, .98), "sleeve_L": (.62, .52, .78, .98), "sleeve_R": (.80, .52, .96, .98)}

def jersey_uvs(o):
    """UV-v1 layout of assets/riders/national_kits (make_national_kits.py): every national
    skinsuit atlas fits the pacer's jersey. Cell u: 0..1 = one turn (1.5 cell width),
    back at u=0, front at u=.5; v: 0 = waist/wrist, 1 = neck/shoulder. Shorts band v<.2 unused."""
    me = o.data
    names = {g.index: g.name for g in o.vertex_groups}
    def region(v):
        best = max(v.groups, key=lambda g: g.weight)
        n = names[best.group]
        if n.endswith(".L"): return "sleeve_L", 1
        if n.endswith(".R"): return "sleeve_R", -1
        return "torso", 0
    arm = {s: (UPPER(s) + V((0, 0, 0.07)), UPPER(s), ELBOW(s), WRIST(s)) for s in (1, -1)}
    def arm_uv(p, s):
        pts = arm[s]; lens = [(b - a).length for a, b in zip(pts, pts[1:])]; total = sum(lens)
        best = (9.0, 0.0, None, None)
        acc = 0.0
        for (a, b), L in zip(zip(pts, pts[1:]), lens):
            d = (b - a).normalized(); t = max(0.0, min(L, (p - a).dot(d)))
            q = a + d * t; dist = (p - q).length
            if dist < best[0]: best = (dist, acc + t, d, q)
            acc += L
        _, along, d, foot = best
        out_ref = V((s, 0, 0)); out_ref = (out_ref - d * out_ref.dot(d)).normalized()
        side_ref = d.cross(out_ref) * s
        q = p - foot
        ang = math.atan2(q.dot(side_ref), q.dot(out_ref))
        u = (0.25 if s > 0 else 0.75) + ang / TAU
        return u % 1.0, max(0.0, min(0.99, 1.0 - along / total))
    def torso_uv(p):
        cy = 0.35 + (p.z - 1.0) * 0.06
        u = (math.atan2(-p.x, p.y - cy) / TAU) % 1.0
        # The visible jersey starts at the trouser waistband (z 1.075): map that to v .47 so
        # the atlas' shorts bridge (v < .45 at the front) stays hidden under the trousers.
        if p.z >= 1.075: v = 0.47 + 0.51 * (p.z - 1.075) / (1.53 - 1.075)
        else: v = 0.2 + 0.27 * max(0.0, (p.z - 0.965)) / 0.11
        return u, max(0.2, min(0.98, v))
    uvl = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        reg = [region(me.vertices[vi]) for vi in poly.vertices]
        name, s = max(set(reg), key=reg.count)
        uvs = []
        for vi in poly.vertices:
            p = me.vertices[vi].co
            uvs.append(list(torso_uv(p) if name == "torso" else arm_uv(p, s)))
        if max(a[0] for a in uvs) - min(a[0] for a in uvs) > 0.5:
            for a in uvs:
                if a[0] < 0.5: a[0] += 1.0
        x0, y0, x1, y1 = KIT_REGIONS[name]
        for li, a in zip(poly.loop_indices, uvs):
            uvl.data[li].uv = (x0 + (x1 - x0) * a[0] / 1.5, y0 + (y1 - y0) * a[1])

def build_body():
    out = {}
    # jersey (torso + sleeves): swappable national kit, default plain black
    jersey = [torso_mesh("torso", TORSO, M["jersey"], "chest")]
    jersey.append(cyl("collar", NECK + V((0, 0, -0.03)), NECK + V((0, -0.003, 0.055)), 0.084, M["jersey"], "neck", r2=0.08, seg=28))
    neck = cyl("SP_Neck", NECK + V((0, 0, 0.03)), HEAD_C + V((0, 0.012, -0.1)), 0.074, M["skin"], "neck", seg=24)
    pants = [torso_mesh("pelvis", [(0.9, 0.345, 0.185, 0.13, 0.14, 1.2), (0.97, 0.345, 0.195, 0.138, 0.165, 1.3), (1.05, 0.342, 0.209, 0.149, 0.2, 1.3), (1.075, 0.343, 0.21, 0.15, 0.199, 1.3)], M["suit"], "hips")]
    piping = []
    for s, sfx in ((1, "L"), (-1, "R")):
        hipj = V((s * HIP_SIDE, 0.34, 0.95))
        pants.append(cyl("thigh", hipj, KNEE(s), 0.1, M["suit"], f"thigh.{sfx}", r2=0.075, seg=28))
        pants.append(sphere("knee", KNEE(s), (0.073, 0.073, 0.073), M["suit"], f"shin.{sfx}", seg=24, rings=14))
        pants.append(cyl("shin", KNEE(s), ANKLE(s) + V((0, 0, 0.03)), 0.07, M["suit"], f"shin.{sfx}", r2=0.058, seg=28))
        pants.append(sphere("hipball", hipj, (0.098, 0.098, 0.098), M["suit"], "hips", seg=24, rings=14))
        sh, el, wr = UPPER(s), ELBOW(s), WRIST(s)
        jersey.append(sphere("shoulder", sh + V((-math.copysign(0.008, sh.x), 0, 0.0)), (0.086, 0.082, 0.082), M["jersey"], f"upper_arm.{sfx}", seg=24, rings=14))
        jersey.append(cyl("upperarm", sh, el, 0.082, M["jersey"], f"upper_arm.{sfx}", r2=0.066, seg=24, caps=False))
        jersey.append(sphere("elbow", el, (0.066, 0.066, 0.066), M["jersey"], f"forearm.{sfx}", seg=20, rings=12))
        jersey.append(cyl("forearm", el, wr, 0.064, M["jersey"], f"forearm.{sfx}", r2=0.052, seg=24, caps=False))
        side = V((s, 0, 0))
        def outward(a, b, r):
            d = (b - a).normalized(); n = (side - d * side.dot(d)).normalized()
            return n * r
        piping.append(tube("pipe_u", [sh + V((0, 0, 0.082)), sh + outward(sh, el, 0.088), el + outward(sh, el, 0.068)], 0.006, M["piping"], f"upper_arm.{sfx}", res=6, bevel_res=2))
        piping.append(tube("pipe_f", [el + outward(el, wr, 0.068), wr + outward(el, wr, 0.054)], 0.0055, M["piping"], f"forearm.{sfx}", res=4, bevel_res=2))
    out["jersey"] = join("SP_Jersey", jersey)
    jersey_uvs(out["jersey"])
    out["suit"] = join("SP_Suit", pants)
    out["piping"] = join("SP_Piping", piping)
    out["neck"] = neck
    # bib (tabard), number front and back (texture: left half front, right half back)
    def bib_uv(p):
        cy = 0.35
        front = p.y < cy
        ux = (0.5 + p.x / 0.48) if front else (0.5 - p.x / 0.48)
        return (ux * 0.5 + (0 if front else 0.5), (p.z - 0.99) / 0.5)
    rings = [r for r in TORSO if 0.99 <= r[0] <= 1.49]
    rings = [(0.995, 0.34, 0.203, 0.142, 0.193, 1.3)] + rings[1:]
    keep = lambda k, t: not (abs(math.cos(t)) > 0.86 and k < len(rings) - 3)
    out["bib"] = torso_mesh("SP_Bib", rings, M["bib"], "chest", grow=0.011, keep=keep, uv_fn=bib_uv, solid=0.004)
    return out

def glove(s, sfx):
    g = []
    c = GRIP_C(s); ax = (GRIP_B(s) - GRIP_A(s)).normalized()
    q = V((1, 0, 0)).rotation_difference(ax)
    # fist wrapped around the grip
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=16, radius=1.0)
    for v in bm.verts:
        x, y, z = v.co
        v.co = V((x * 0.06, y * 0.047, z * 0.05 + 0.012))
    # local frame: X along the grip (backwards), Y = inward for s=1, Z up
    ly = V((0, 0, 1)).cross(ax).normalized(); lz = ax.cross(ly).normalized()
    rot = Matrix((ax, ly, lz)).transposed()
    m = Matrix.Translation(c) @ rot.to_4x4()
    xf(bm, m)
    g.append(new_obj("fist", bm, M["glove"], f"hand.{sfx}"))
    # knuckle roll over the top, thumb on the inside
    g.append(cyl("knuckles", c + rot @ V((-0.05, 0.0, 0.032)), c + rot @ V((0.05, 0.0, 0.032)), 0.024, M["glove"], f"hand.{sfx}", seg=18))
    g.append(sphere("thumb", c + rot @ V((-0.03, s * 0.03, 0.035)), (0.034, 0.02, 0.018), M["glove"], f"hand.{sfx}", rot=rot.to_quaternion(), seg=14, rings=10))
    g.append(cyl("cuff", WRIST(s) + (WRIST(s) - ELBOW(s)).normalized() * -0.02, WRIST(s) + (c - WRIST(s)) * 0.5, 0.054, M["glove"], f"hand.{sfx}", r2=0.046, seg=24))
    return join(f"SP_Glove.{sfx}", g)

def boot(s, sfx):
    a = ANKLE(s)
    b = []
    b.append(box("boot", V((a.x, a.y - 0.05, PEG_Z + 0.045)), (0.1, 0.25, 0.085), M["boot"], f"foot.{sfx}", bevel=0.04, segs=5))
    b.append(sphere("toe", V((a.x, a.y - 0.15, PEG_Z + 0.05)), (0.052, 0.06, 0.048), M["boot"], f"foot.{sfx}", seg=20, rings=12))
    b.append(cyl("shaft", V((a.x, a.y + 0.01, PEG_Z + 0.04)), a + V((0, 0, 0.08)), 0.058, M["boot"], f"foot.{sfx}", r2=0.06, seg=28))
    b.append(box("sole", V((a.x, a.y - 0.065, PEG_Z + 0.006)), (0.104, 0.3, 0.014), M["sole"], f"foot.{sfx}", bevel=0.006, segs=2))
    return join(f"SP_Boot.{sfx}", b)

# ================================================================ RIG
BONES = []   # (name, head, tail, parent)
def B(name, head, tail, parent=None): BONES.append((name, V(head), V(tail), parent))

B("root", (0, 0, 0), (0, 0, 0.25))
B("hips", (0, 0.34, 0.98), (0, 0.345, 1.08), "root")
B("spine", (0, 0.345, 1.08), CHEST, "hips")
B("chest", CHEST, NECK, "spine")
B("neck", NECK, HEAD_C + V((0, 0, -0.1)), "chest")
B("head", HEAD_C + V((0, 0, -0.1)), HEAD_C + V((0, 0, 0.18)), "neck")
for s, sfx in ((1, "L"), (-1, "R")):
    B(f"shoulder.{sfx}", NECK + V((s * 0.03, 0, -0.04)), UPPER(s), "chest")
    B(f"upper_arm.{sfx}", UPPER(s), ELBOW(s), f"shoulder.{sfx}")
    B(f"forearm.{sfx}", ELBOW(s), WRIST(s), f"upper_arm.{sfx}")
    B(f"hand.{sfx}", WRIST(s), GRIP_C(s) + V((0, -0.06, 0.0)), f"forearm.{sfx}")
    B(f"thigh.{sfx}", V((s * HIP_SIDE, 0.34, 0.96)), KNEE(s), "hips")
    B(f"shin.{sfx}", KNEE(s), ANKLE(s), f"thigh.{sfx}")
    B(f"foot.{sfx}", ANKLE(s), V((ANKLE(s).x, ANKLE(s).y - 0.16, PEG_Z + 0.03)), f"shin.{sfx}")
B("wheel.F", FA, FA + V((0.2, 0, 0)), "root")
B("wheel.R", RA, RA + V((0.2, 0, 0)), "root")
B("roller", ROLLER, ROLLER + V((0.15, 0, 0)), "root")

def build_rig():
    arm = bpy.data.armatures.new("SP_Rig"); rig = bpy.data.objects.new("SP_Rig", arm); COL.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for name, h, t, p in BONES:
        eb = arm.edit_bones.new(name); eb.head = h; eb.tail = t
        eb.roll = 0.0
        if p: eb.parent = arm.edit_bones[p]
        eb.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig

def torso_weights(o):
    """Smooth hips/spine/chest blend on the torso so leaning bends rather than shears."""
    vg = {n: (o.vertex_groups.get(n) or o.vertex_groups.new(name=n)) for n in ("hips", "spine", "chest")}
    ids = [v.index for v in o.data.vertices if any(g.group == vg["chest"].index for g in v.groups)]
    for i in ids:
        z = o.data.vertices[i].co.z
        wh = max(0.0, min(1.0, (1.1 - z) / 0.12))
        wc = max(0.0, min(1.0, (z - 1.22) / 0.12))
        ws = max(0.0, 1.0 - wh - wc)
        vg["chest"].add([i], wc, 'REPLACE'); vg["spine"].add([i], ws, 'REPLACE'); vg["hips"].add([i], wh, 'REPLACE')

def skin(rig, objs):
    for o in objs:
        o.parent = rig
        md = o.modifiers.new("Armature", 'ARMATURE'); md.object = rig

# ================================================================ ANIMATION
FR = 24   # keys on frames 1..25 (last = first), same time range as the derny clips

def smooth(x): x = max(0.0, min(1.0, x)); return x * x * (3 - 2 * x)

def pose_clip(rig, name, fn, wheels=True):
    """fn(f, phase) -> dict bone -> (loc Vector or None, quat or None) for FK bones,
    plus 'hand.L'/'hand.R' armature-space matrices; arms/legs solved by 2-bone IK to
    keep hands on the grips and feet on the plates."""
    act = bpy.data.actions.new(name)
    rig.animation_data_create(); rig.animation_data.action = act
    pb = rig.pose.bones
    for p in pb: p.rotation_mode = 'QUATERNION'
    rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
    for f in range(1, FR + 2):
        ph = (f - 1) / FR
        for p in pb: p.location = (0, 0, 0); p.rotation_quaternion = (1, 0, 0, 0)
        spec = fn(f, ph)
        for bn, (loc, q) in spec.get("fk", {}).items():
            if loc is not None: pb[bn].location = loc
            if q is not None: pb[bn].rotation_quaternion = q
        bpy.context.view_layer.update()
        # IK for arms and legs
        for sfx in ("L", "R"):
            hand_m = spec.get(f"hand.{sfx}", rest[f"hand.{sfx}"])
            solve_two_bone(rig, f"upper_arm.{sfx}", f"forearm.{sfx}", hand_m.to_translation(), rest)
            set_world(rig, f"hand.{sfx}", hand_m)
            foot_m = rest[f"foot.{sfx}"]
            solve_two_bone(rig, f"thigh.{sfx}", f"shin.{sfx}", foot_m.to_translation(), rest)
            set_world(rig, f"foot.{sfx}", foot_m)
        if wheels:   # bone Y = world X; positive = rolling forward (-Y)
            for wn in ("wheel.F", "wheel.R"):
                pb[wn].rotation_quaternion = Quaternion((0, 1, 0), TAU * ph) if f <= FR else Quaternion()
        for p in pb:
            p.keyframe_insert("location", frame=f, group=p.name)
            p.keyframe_insert("rotation_quaternion", frame=f, group=p.name)
    act.use_fake_user = True
    return act

def set_world(rig, bn, m_arm):
    pbn = rig.pose.bones[bn]
    pbn.matrix = m_arm
    bpy.context.view_layer.update()

def solve_two_bone(rig, upper, lower, target, rest):
    pb = rig.pose.bones
    a = pb[upper]; b = pb[lower]
    root = a.head.copy()                                   # armature space, current pose
    l1 = (rest[upper].to_translation() - rest[lower].to_translation()).length
    l2 = (rest[lower].to_translation() - (rest[lower] @ V((0, rig.data.bones[lower].length, 0)))).length
    to_t = target - root; d = min(to_t.length, (l1 + l2) * 0.9999)
    # rest bend plane
    r0 = rest[upper].to_translation(); r1 = rest[lower].to_translation(); r2 = rest[lower] @ V((0, rig.data.bones[lower].length, 0))
    pole_rest = (r1 - (r0 + (r2 - r0).normalized() * (r1 - r0).dot((r2 - r0).normalized())))
    # pole follows the parent of the chain
    par = a.parent
    if par:
        prest = rig.data.bones[par.name].matrix_local; pnow = par.matrix
        pole = (pnow.to_3x3() @ prest.to_3x3().inverted() @ pole_rest)
    else:
        pole = pole_rest
    dirn = to_t.normalized()
    pole = (pole - dirn * pole.dot(dirn)).normalized()
    cos_a = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)
    ang = math.acos(max(-1, min(1, cos_a)))
    elbow = root + dirn * (math.cos(ang) * l1) + pole * (math.sin(ang) * l1)
    def aim(pbone, head, tail, rest_m, roll_ref):
        y = (tail - head).normalized()
        # keep bone roll close to rest by transforming the rest x axis with minimal rotation
        ry = rest_m.to_3x3() @ V((0, 1, 0))
        q = ry.rotation_difference(y)
        m3 = q.to_matrix() @ rest_m.to_3x3()
        m = m3.to_4x4(); m.translation = head
        pbone.matrix = m
        bpy.context.view_layer.update()
    aim(a, root, elbow, rest[upper], None)
    aim(b, elbow, target, rest[lower], None)

def body_fk(lean=0.0, yaw=0.0, bob=0.0, sway=0.0, neck_yaw=0.0, head_yaw=0.0, head_pitch=0.0, head_roll=0.0, chest_yaw=0.0):
    q = lambda ax, a: Quaternion(ax, a)
    # bone-local axes: for vertical bones local Y = world Z, local X = world X, local Z = world -Y
    return {
        "hips": (V((sway, bob, 0)) if (bob or sway) else None, q((1, 0, 0), lean * 0.4) @ q((0, 1, 0), yaw * 0.3)),
        "spine": (None, q((1, 0, 0), lean * 0.6) @ q((0, 1, 0), yaw * 0.5)),
        "chest": (None, q((0, 1, 0), chest_yaw + yaw * 0.2)),
        "neck": (None, q((0, 1, 0), neck_yaw) @ q((1, 0, 0), -lean * 0.7 + head_pitch * 0.3)),
        "head": (None, q((0, 1, 0), head_yaw) @ q((1, 0, 0), head_pitch * 0.7) @ q((0, 0, 1), head_roll)),
    }

def clip_ride(f, ph):
    s1 = math.sin(TAU * ph); s2 = math.sin(TAU * 2 * ph)
    return {"fk": body_fk(bob=0.006 * s2, sway=0.004 * s1, yaw=math.radians(1.2) * s1, head_yaw=-math.radians(1.5) * s1,
                          head_pitch=math.radians(1.0) * s2, lean=math.radians(0.8) * s2)}

def env(ph, a=0.18, b=0.82):
    return smooth(ph / a) * (1 - smooth((ph - b) / (1 - b)))

def clip_lookback(f, ph):
    e = env(ph, 0.25, 0.72)
    # look back over the left shoulder at the stayer on the roller
    return {"fk": body_fk(chest_yaw=math.radians(9) * e, neck_yaw=math.radians(30) * e, head_yaw=math.radians(52) * e,
                          head_pitch=-math.radians(6) * e, head_roll=math.radians(-5) * e)}

def rot_about(m, center, axis, ang):
    return Matrix.Translation(center) @ Matrix.Rotation(ang, 4, axis) @ Matrix.Translation(-center) @ m

def clip_speedup(f, ph, rig_rest=None):
    e = env(ph, 0.2, 0.75)
    nod = math.sin(min(1.0, ph / 0.45) * math.pi) * (ph < 0.45)
    hr = REST["hand.R"]; ax = (GRIP_B(-1) - GRIP_A(-1)).normalized()
    # throttle roll on the right grip, small forward lean and a nod "OK, faster"
    hand_r = rot_about(hr, GRIP_C(-1), ax, -math.radians(38) * e)
    return {"fk": body_fk(lean=math.radians(5) * e, head_pitch=math.radians(14) * nod), "hand.R": hand_r}

def clip_slowdown(f, ph):
    e = env(ph, 0.2, 0.78)
    hl = REST["hand.L"]
    # left hand off the grip, palm down, two calming pats; right hand eases the throttle
    pat = 0.035 * (0.5 - 0.5 * math.cos(TAU * 2 * min(1.0, max(0.0, (ph - 0.22) / 0.5)))) * e
    lift = Matrix.Translation(V((0.15, 0.05, 0.03)) * e + V((0, 0, -pat)))
    palm = rot_about(hl, GRIP_C(1), V((0, 1, 0)), math.radians(15) * e)
    hand_l = lift @ palm
    hr = REST["hand.R"]; ax = (GRIP_B(-1) - GRIP_A(-1)).normalized()
    hand_r = rot_about(hr, GRIP_C(-1), ax, math.radians(14) * e)
    return {"fk": body_fk(lean=-math.radians(4) * e, head_pitch=-math.radians(4) * e, chest_yaw=math.radians(4) * e), "hand.L": hand_l, "hand.R": hand_r}

# ================================================================ BUILD
_skin_png = os.path.join(os.path.abspath(ARGS.texdir), "stayer_pilot_skin.png")
skin_texture(_skin_png)
M["skin_face"] = mat("Skin_Face_Stayer", (0.8, 0.8, 0.8), 0.45, image=_skin_png)
bike = build_bike()
head = build_head()
body = build_body()
gloves = [glove(1, "L"), glove(-1, "R")]
boots = [boot(1, "L"), boot(-1, "R")]
torso_weights(body["jersey"])
rig = build_rig()
REST = {b.name: b.matrix_local.copy() for b in rig.data.bones}
meshes = [o for o in bpy.data.objects if o.type == 'MESH']
skin(rig, meshes)

acts = [pose_clip(rig, "SP_StayerRide", clip_ride),
        pose_clip(rig, "SP_StayerLookBack", clip_lookback),
        pose_clip(rig, "SP_StayerSpeedUp", clip_speedup),
        pose_clip(rig, "SP_StayerSlowDown", clip_slowdown)]
rig.animation_data.action = acts[0]
SC.frame_start, SC.frame_end = 1, FR + 1
SC.frame_set(1)

# stats
tri = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
print("STAYER_TRIS", tri, "objects", len(meshes))

if ARGS.blend:
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(ARGS.blend))
bpy.ops.export_scene.gltf(filepath=os.path.abspath(ARGS.out), export_format='GLB', export_animations=True,
                          export_animation_mode='ACTIONS', export_skins=True, export_yup=True, export_apply=False,
                          export_force_sampling=True, export_frame_range=False)
print("EXPORTED", ARGS.out)
