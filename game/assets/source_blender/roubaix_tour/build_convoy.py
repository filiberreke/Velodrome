"""Race convoy for the ride through Roubaix: red organisation car and TV passenger for the
heavy motorbike of stayer_pilot.glb. Run with Blender's Python: python build_convoy.py
Written in game axes (x right-hand side, y up, z forward); converted on output."""
import math, os
import bpy, bmesh
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../../roubaix_tour")
SAIRA = os.path.join(HERE, "../../fonts/Saira-BlackItalic.ttf")
INTER = os.path.join(HERE, "../../fonts/Inter-ExtraBoldItalic.otf")


def b(p):
    return Vector((p[0], -p[2], p[1]))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgb, rough=.5, metal=0.0, glow=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n = m.node_tree.nodes["Principled BSDF"]
    lin = [(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4) for c in rgb]
    n.inputs["Base Color"].default_value = (*lin, 1)
    n.inputs["Roughness"].default_value = rough
    n.inputs["Metallic"].default_value = metal
    if glow:
        n.inputs["Emission Color"].default_value = (*lin, 1)
        n.inputs["Emission Strength"].default_value = glow
    return m


def finish(bm, material, smooth=True, bevel=0.0, seg=2, angle=35):
    me = bpy.data.meshes.new("part")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("part", me)
    bpy.context.collection.objects.link(o)
    me.materials.append(material)
    if bevel:
        mod = o.modifiers.new("b", "BEVEL")
        mod.width, mod.segments, mod.limit_method, mod.angle_limit = bevel, seg, "ANGLE", math.radians(angle)
    for p in me.polygons:
        p.use_smooth = smooth
    if smooth:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(42))
        o.select_set(False)
    return o


def box(c, s, material, bevel=.012, rot=None, seg=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        p = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))  # game axes
        if rot:
            p = rot @ p
        v.co = b((p.x + c[0], p.y + c[1], p.z + c[2]))
    return finish(bm, material, True, bevel, seg)


def limb(p0, p1, r0, r1, material, seg=14):
    a, c = b(p0), b(p1)
    axis = c - a
    bm = bmesh.new()
    rings = []
    q = axis.to_track_quat("Z", "Y")
    steps = [(-r0 * .98, .16), (-r0 * .7, .71), (0, 1.0)]
    prof = [(d, r0 * k) for d, k in steps] + [(axis.length + d, r1 * k) for d, k in [(0, 1.0), (r1 * .7, .71), (r1 * .98, .16)]]
    for d, r in prof:
        rings.append([bm.verts.new(a + q @ Vector((math.cos(t) * r, math.sin(t) * r, d))) for t in [math.tau * k / seg for k in range(seg)]])
    for i in range(len(rings) - 1):
        for k in range(seg):
            bm.faces.new([rings[i][k], rings[i][(k + 1) % seg], rings[i + 1][(k + 1) % seg], rings[i + 1][k]])
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    return finish(bm, material)


def ball(c, r, material, u=20, v=14):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1)
    for x in bm.verts:
        x.co = b((x.co.x * r[0] + c[0], x.co.z * r[1] + c[1], x.co.y * r[2] + c[2]))
    return finish(bm, material)


def tube(c, r, depth, material, axis="x", seg=24, bevel=.01):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=depth)
    for v in bm.verts:
        x, y, z = v.co
        p = {"x": (z, x, y), "y": (x, z, y), "z": (x, y, z)}[axis]
        v.co = b((p[0] + c[0], p[1] + c[1], p[2] + c[2]))
    return finish(bm, material, True, bevel)


def text(s, c, size, material, face, up=(0, 1, 0), font=SAIRA, width=None):
    """Flat lettering; `face` is the direction it looks at, both in game axes."""
    cu = bpy.data.curves.new("t", "FONT")
    cu.body, cu.size, cu.align_x, cu.align_y = s, size, "CENTER", "CENTER"
    cu.font = bpy.data.fonts.load(font, check_existing=True)
    cu.resolution_u = 3
    o = bpy.data.objects.new("t", cu)
    bpy.context.collection.objects.link(o)
    z, y = b(face).normalized(), b(up).normalized()
    y = (y - z * y.dot(z)).normalized()
    x = y.cross(z)
    bpy.context.view_layer.update()
    if width and o.dimensions.x > width:
        cu.size *= width / o.dimensions.x
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.transform(Matrix.Translation(b(c)) @ Matrix((x, y, z)).transposed().to_4x4())
    bpy.data.objects.remove(o)
    n = bpy.data.objects.new("t", me)
    me.materials.clear()
    me.materials.append(material)
    bpy.context.collection.objects.link(n)
    return n


def loft(sections, material, caps=True, angle=42):
    bm = bmesh.new()
    rows = [[bm.verts.new(b(p)) for p in s] for s in sections]
    for i in range(len(rows) - 1):
        for k in range(len(rows[0])):
            j = (k + 1) % len(rows[0])
            bm.faces.new([rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k]])
    if caps:
        bm.faces.new(rows[0][::-1])
        bm.faces.new(rows[-1])
    return finish(bm, material, True)


def export(name, label):
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    for o in objs:
        o.select_set(True)
    bpy.ops.object.join()
    j = bpy.context.view_layer.objects.active
    j.name = j.data.name = label
    tris = sum(len(p.vertices) - 2 for p in j.data.polygons)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
    print(name, tris, "triangles", len(j.data.materials), "materials")


# ------------------------------------------------------------------ the red car
def car():
    reset()
    red = mat("Car red", (.80, .045, .06), .28, .15)
    glass = mat("Car glass", (.07, .09, .11), .12)
    black = mat("Car black", (.05, .05, .055), .55)
    white = mat("Car lettering", (.97, .97, .95), .5)
    chrome = mat("Car alu", (.72, .74, .76), .3, .7)
    lamp = mat("Headlight", (.95, .97, 1.0), .2, 0, .8)
    tail = mat("Tail light", (.75, .02, .03), .3, 0, .5)
    amber = mat("Amber", (1.0, .55, .05), .3, 0, 1.0)
    yellow = mat("Plate", (.92, .82, .16), .5)

    def body_section(z, w, sill, belt, crown):
        half = [(0, sill), (w * .90, sill), (w * .985, sill + .10), (w, sill + .27), (w * .992, belt - .17), (w * .965, belt - .05), (w * .90, belt), (w * .55, belt + crown * .8), (0, belt + crown)]
        return [(x, y, z) for x, y in half] + [(-x, y, z) for x, y in half[-2:0:-1]]

    # nose at +z; a mid-size estate car, 4.70 m long
    loft([body_section(*s) for s in [(2.36, .62, .36, .62, .01), (2.31, .74, .27, .70, .02), (2.18, .83, .21, .76, .03), (1.95, .89, .19, .83, .035),
                                    (1.40, .915, .18, .92, .035), (.95, .92, .18, .975, .03), (0, .925, .18, .99, .0), (-1.2, .925, .18, 1.0, .0),
                                    (-1.95, .905, .20, 1.0, .0), (-2.20, .87, .24, .97, .0), (-2.31, .80, .32, .90, .0)]], red)

    def cabin(z, w, y0, w1, y1):
        half = [(w, y0), (w1 + .015, y1 - .06), (w1 - .06, y1), (0, y1 + .025)]
        return [(x, y, z) for x, y in half] + [(-x, y, z) for x, y in half[-2::-1]]

    # Glass house, then painted roof and pillars just outside it.
    loft([cabin(1.02, .80, .96, .76, .985), cabin(.62, .835, .97, .69, 1.24), cabin(.22, .845, .97, .64, 1.445), cabin(-.6, .85, .98, .635, 1.475),
          cabin(-1.5, .845, .98, .62, 1.45), cabin(-1.98, .83, .98, .62, 1.33), cabin(-2.24, .80, .95, .74, .98)], glass)

    def roof(z, w, y, t=.03):
        half = [(w + .035, y - .075), (w + .012, y - .012), (w - .05, y + .014), (0, y + .04)]
        inner = [(0, y - .02), (w - .05, y - .04)]
        return [(x, yy, z) for x, yy in half] + [(-x, yy, z) for x, yy in half[-2::-1]] + [(-x, yy, z) for x, yy in inner[::-1]] + [(x, yy, z) for x, yy in inner[1:]]

    loft([roof(.27, .632, 1.425), roof(.1, .640, 1.452), roof(-.6, .635, 1.478), roof(-1.5, .62, 1.453), roof(-1.80, .615, 1.415)], red)
    for side in (-1, 1):
        def bar(p, q, w=.036, m=red):
            limb((side * p[0], p[1], p[2]), (side * q[0], q[1], q[2]), w, w, m, 8)
        bar((.80, .96, 1.00), (.655, 1.41, .26))
        bar((.852, .98, -.42), (.655, 1.43, -.40), .040, black)
        bar((.85, .98, -1.36), (.645, 1.42, -1.28), .044)
        bar((.82, .97, -2.18), (.625, 1.39, -1.80), .052)
        box((side * .97, 1.03, .72), (.17, .13, .10), red, .04)
        limb((side * .84, .98, .74), (side * .93, 1.0, .73), .018, .018, black, 8)
        for z in (.98 + .02, -.40):  # door shut lines
            pass
        for z in (.80, -.42, -1.33):
            box((side * .922, .62, z), (.012, .66, .010), black, 0)
        for z in (.05, -1.0):
            box((side * .932, .80, z), (.02, .03, .17), chrome, .006)
        box((side * .922, .235, -.12), (.03, .10, 2.10), black, .01)
        for z in (1.42, -1.42):
            tube((side * .84, .335, z), .392, .185, black, "x", 30, .012)
            tube((side * .858, .325, z), .325, .19, mat("Tyre", (.035, .035, .04), .8), "x", 30, .03)
            tube((side * .950, .325, z), .215, .02, chrome, "x", 24, .006)
            for k in range(5):
                a = k * math.tau / 5
                limb((side * .958, .325, z), (side * .958, .325 + math.sin(a) * .20, z + math.cos(a) * .20), .030, .022, chrome, 6)
        box((side * .635, .685, 2.215), (.36, .115, .13), lamp, .04, Matrix.Rotation(side * -.32, 3, "Y"))
        box((side * .74, .80, -2.22), (.20, .19, .14), tail, .03, Matrix.Rotation(side * .3, 3, "Y"))
        text("VÉLODROME", (side * .937, .70, -.30), .26, white, (side, .03, 0), width=1.55)
        text("DIRECTION DE COURSE", (side * .937, .47, -.30), .12, white, (side, 0, 0), width=1.5)
        tube((side * .5, 1.55, -1.0), .012, 1.0, black, "z", 8, 0)
        limb((side * .5, 1.46, -.62), (side * .5, 1.55, -.62), .011, .011, black, 6)
        limb((side * .5, 1.46, -1.4), (side * .5, 1.55, -1.4), .011, .011, black, 6)
    box((0, .60, 2.335), (.98, .17, .05), black, .02)
    box((0, .33, 2.31), (1.24, .15, .07), black, .02)
    box((0, .47, 2.365), (.52, .11, .012), yellow, 0)
    text("1896", (0, .47, 2.374), .10, black, (0, 0, 1))
    box((0, .36, -2.31), (1.30, .20, .06), black, .02)
    box((0, .72, -2.325), (.52, .11, .012), yellow, 0)
    text("1896", (0, .72, -2.334), .10, black, (0, 0, -1))
    box((0, 1.20, -2.055), (1.16, .012, .012), black, 0)
    text("ORGANISATION", (0, .950, 1.58), .30, white, (0, 1, .165), (0, .1, -1), width=1.35)
    text("ORGANISATION", (0, .905, -2.30), .12, white, (0, .2, -1), width=.9)
    # sunroof opening for the race director, light bar and radio aerials
    box((0, 1.512, -.42), (.72, .018, .66), black, .008)
    box((0, 1.512, -.42), (.62, .024, .56), mat("Cabin dark", (.02, .02, .022), .9), 0)
    box((0, 1.575, -1.22), (.98, .05, .16), black, .012)
    for x in (-.40, .40):
        box((x, 1.625, -1.22), (.17, .075, .13), amber, .025)
    box((0, 1.66, -1.22), (.46, .17, .035), white, .006)
    text("DIRECTION", (0, 1.66, -1.200), .095, red, (0, 0, 1), width=.42)
    text("DIRECTION", (0, 1.66, -1.240), .095, red, (0, 0, -1), width=.42)
    for x, z, h in ((-.45, -1.62, .95), (.45, -1.62, .7)):
        limb((x, 1.44, z), (x, 1.44 + h, z - .16), .007, .003, black, 6)
    export("race_car.glb", "RaceCar")


# ------------------------------------------------------------------ TV passenger
def cameraman_head(at):
    """Open helmet with a friendly face in it; `at` is the neck. Looks along +z."""
    skin = mat("TV skin", (.86, .62, .47), .6)
    blush = mat("TV nose", (.88, .57, .44), .6)
    shell = mat("TV helmet", (.93, .93, .91), .25)
    navy = mat("TV jacket", (.095, .16, .41), .7)
    kit = mat("TV camera", (.06, .065, .075), .45)
    white = mat("TV white", (.96, .96, .94), .6)
    hair = mat("TV hair", (.58, .40, .20), .8)
    lips = mat("TV lips", (.42, .13, .12), .6)

    def p(x, y, z):
        return (at[0] + x, at[1] + y, at[2] + z)
    limb(p(0, -.08, .010), p(0, 0, 0), .060, .055, skin)
    ball(p(0, .125, .004), (.128, .152, .138), skin, 26, 18)
    # Helmet: a shell that stops above the brows and leaves the face free.
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=20, radius=1)
    # Straight cuts, on the unit ball in Blender's axes: front (-y), brows and neck (z).
    for co, no in (((0, -.10, 0), (0, 1, 0)), ((0, 0, .36), (0, 0, 1)), ((0, 0, -.62), (0, 0, 1))):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)
    drop = []
    for face in bm.faces:
        c = face.calc_center_median()
        if (-c.y > .10 and c.z < .36) or c.z < -.62:
            drop.append(face)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    for v in bm.verts:
        x, y, z = v.co.x, v.co.z, -v.co.y
        v.co = b(p(x * .158, y * .160 + .160, z * .172 - .012))
    cap = finish(bm, shell)
    thick = cap.modifiers.new("s", "SOLIDIFY")
    thick.thickness, thick.offset = .016, -1.0
    box(p(0, .222, .146), (.215, .014, .078), navy, .006, Matrix.Rotation(.22, 3, "X"))  # peak
    for s in (-1, 1):
        ball(p(s * .046, .148, .122), (.0265, .030, .016), white, 16, 12)
        ball(p(s * .043, .146, .1365), (.0125, .015, .0055), kit, 12, 8)
        ball(p(s * .040, .152, .1415), (.0038, .0045, .002), white, 8, 6)
        limb(p(s * .024, .186, .131), p(s * .070, .189, .119), .0062, .0045, hair, 8)
        limb(p(s * .004, .074, .140), p(s * .050, .063, .126), .0125, .0060, hair, 10)  # moustache
        limb(p(s * .128, .115, .035), p(s * .062, -.012, .070), .0055, .0055, kit, 6)  # strap
        ball(p(s * .140, .110, .010), (.020, .036, .030), kit, 14, 10)  # headset
    limb(p(-.062, -.012, .070), p(.062, -.012, .070), .0060, .0060, kit, 6)
    ball(p(0, .106, .142), (.0185, .0205, .023), blush, 14, 10)
    bend = [(-.036, .050), (-.018, .040), (0, .037), (.018, .040), (.036, .050)]
    for (x0, y0), (x1, y1) in zip(bend, bend[1:]):
        limb(p(x0, y0, .1335 - abs(x0) * .16), p(x1, y1, .1335 - abs(x1) * .16), .0052, .0052, lips, 6)
    limb(p(-.146, .092, .020), p(-.052, .022, .134), .0055, .0055, kit, 6)  # microphone
    ball(p(-.048, .020, .137), (.011, .010, .011), kit, 10, 8)


def passenger():
    """Cameraman behind the rider of stayer_pilot.glb. He always faces the road (+z), as the
    rules want, and films ahead from the shoulder. The one who films you is operator()."""
    reset()
    navy = mat("TV jacket", (.095, .16, .41), .7)
    gold = mat("TV vest", (.965, .76, .12), .65)
    dark = mat("TV trousers", (.075, .08, .095), .75)
    skin = mat("TV skin", (.86, .62, .47), .6)
    shell = mat("TV helmet", (.93, .93, .91), .25)
    visor = mat("TV visor", (.05, .06, .08), .12)
    kit = mat("TV camera", (.06, .065, .075), .45)
    alu = mat("TV alu", (.62, .64, .66), .35, .6)
    red = mat("TV tally", (.95, .04, .04), .4, 0, 2.0)
    white = mat("TV white", (.96, .96, .94), .6)
    y, z = .985, -.86
    # seat, side cases and rack in place of the stayer's roller
    box((0, y - .115, z + .02), (.34, .08, .52), dark, .035)
    for s in (-1, 1):
        box((s * .29, .70, z - .04), (.17, .36, .46), navy, .035)
        text("EUROMAX", (s * .379, .74, z - .04), .085, gold, (s, 0, 0), font=INTER, width=.40)
        text("CYCLING", (s * .379, .64, z - .04), .055, white, (s, 0, 0), font=INTER, width=.40)
        limb((s * .20, .86, z - .22), (s * .30, .90, z + .20), .012, .012, alu, 8)
        # knees on both sides of the driver, boots on the rear pegs in front of the cases
        limb((s * .10, y, z), (s * .245, y - .02, z + .40), .088, .070, dark)
        limb((s * .245, y - .02, z + .40), (s * .255, .58, z + .30), .066, .050, dark)
        ball((s * .258, .535, z + .35), (.055, .052, .13), kit)
        limb((s * .16, .49, z + .33), (s * .32, .49, z + .33), .014, .014, alu, 8)
    limb((0, y + .02, z), (0, y + .20, z + .015), .155, .165, navy, 18)
    limb((0, y + .20, z + .015), (0, y + .44, z + .035), .168, .135, gold, 18)
    text("TV", (0, y + .325, z - .150), .18, navy, (0, 0, -1), font=INTER)
    text("TV", (0, y + .27, z + .222), .17, navy, (0, 0, 1), font=INTER)
    cameraman_head((0, y + .58, z + .020))
    # The camera, on his right side (-x). f = the way it looks.
    f = 1.0
    cx, cy, cz = -.255, y + .640, z + .13
    box((cx, cy, cz), (.115, .150, .40), kit, .02)
    box((cx, cy + .012, cz - f * .235), (.10, .13, .11), kit, .02)
    tube((cx, cy + .005, cz + f * .285), .052, .20, kit, "z", 22, .006)
    tube((cx, cy + .005, cz + f * .392), .062, .045, kit, "z", 22, .004)
    tube((cx, cy + .005, cz + f * .413), .046, .008, visor, "z", 22, 0)
    ball((cx - .045, cy + .088, cz + f * .185), (.012, .012, .012), red, 10, 8)
    text("EUROMAX", (cx - .0595, cy, cz - f * .02), .075, gold, (-1, 0, 0), font=INTER, width=.33)
    box((cx - .02, cy + .105, cz + .06), (.05, .045, .22), kit, .012)
    limb((cx + .055, cy + .035, cz + .02), (cx + .12, cy + .035, cz + .04), .026, .030, kit, 10)
    text("EUROMAX", (cx + .0595, cy, cz - .02), .075, gold, (1, 0, 0), font=INTER, width=.33)
    limb((cx, cy + .08, cz - .10), (cx, cy + .36, cz - .16), .006, .003, kit, 6)
    # right hand on the lens, left hand on the driver's shoulder
    limb((-.165, y + .41, z + .03), (-.36, y + .27, z + .18), .058, .048, navy)
    limb((-.36, y + .27, z + .18), (cx - .01, cy - .085, cz + .235), .046, .037, navy)
    ball((cx - .005, cy - .060, cz + .265), (.040, .034, .050), kit, 14, 10)
    limb((.165, y + .41, z + .03), (.29, y + .25, z + .16), .058, .048, navy)
    limb((.29, y + .25, z + .16), (.20, y + .33, z + .42), .046, .037, navy)
    ball((.185, y + .345, z + .45), (.040, .034, .050), kit, 14, 10)
    export("tv_passenger.glb", "TvPassenger")


def operator():
    """The cameraman of the first motorbike, in loose parts: tour_operator.gd turns the camera,
    the head and the arms while he comes alongside. His back stays straight; that is the rule.
    Head: around the neck. Camera: around its middle, lens to +z. Upper, Fore: along +z, .27 m."""
    reset()
    navy = mat("TV jacket", (.095, .16, .41), .7)
    gold = mat("TV vest", (.965, .76, .12), .65)
    dark = mat("TV trousers", (.075, .08, .095), .75)
    skin = mat("TV skin", (.86, .62, .47), .6)
    shell = mat("TV helmet", (.93, .93, .91), .25)
    visor = mat("TV visor", (.05, .06, .08), .12)
    kit = mat("TV camera", (.06, .065, .075), .45)
    alu = mat("TV alu", (.62, .64, .66), .35, .6)
    red = mat("TV tally", (.95, .04, .04), .4, 0, 2.0)
    white = mat("TV white", (.96, .96, .94), .6)
    parts = []

    def part(name):
        new = [o for o in bpy.context.scene.objects if o not in parts]
        bpy.ops.object.select_all(action="DESELECT")
        for o in new:
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            for m in list(o.modifiers):
                bpy.ops.object.modifier_apply(modifier=m.name)
        if len(new) > 1:
            bpy.ops.object.join()
        whole = bpy.context.view_layer.objects.active
        whole.name = whole.data.name = name
        parts.append(whole)

    y, z = .985, -.86
    box((0, y - .115, z + .02), (.34, .08, .52), dark, .035)
    for s in (-1, 1):
        box((s * .29, .70, z - .04), (.17, .36, .46), navy, .035)
        text("EUROMAX", (s * .379, .74, z - .04), .085, gold, (s, 0, 0), font=INTER, width=.40)
        text("CYCLING", (s * .379, .64, z - .04), .055, white, (s, 0, 0), font=INTER, width=.40)
        limb((s * .20, .86, z - .22), (s * .30, .90, z + .20), .012, .012, alu, 8)
        limb((s * .10, y, z), (s * .245, y - .02, z + .40), .088, .070, dark)
        limb((s * .245, y - .02, z + .40), (s * .255, .58, z + .30), .066, .050, dark)
        ball((s * .258, .535, z + .35), (.055, .052, .13), kit)
        limb((s * .16, .49, z + .33), (s * .32, .49, z + .33), .014, .014, alu, 8)
        ball((s * .160, y + .41, z + .03), (.066, .064, .066), navy, 14, 10)
    limb((0, y + .02, z), (0, y + .20, z + .015), .155, .165, navy, 18)
    limb((0, y + .20, z + .015), (0, y + .44, z + .035), .168, .135, gold, 18)
    text("TV", (0, y + .325, z - .150), .18, navy, (0, 0, -1), font=INTER)
    text("TV", (0, y + .27, z + .222), .17, navy, (0, 0, 1), font=INTER)
    part("Body")
    cameraman_head((0, 0, 0))
    part("Head")
    box((0, 0, 0), (.115, .150, .40), kit, .02)
    box((0, .012, -.235), (.10, .13, .11), kit, .02)
    tube((0, .005, .285), .052, .20, kit, "z", 22, .006)
    tube((0, .005, .392), .062, .045, kit, "z", 22, .004)
    tube((0, .005, .413), .046, .008, visor, "z", 22, 0)
    box((0, .105, .04), (.05, .045, .24), kit, .012)
    for s in (-1, 1):
        ball((s * .045, .088, .185), (.012, .012, .012), red, 10, 8)
        text("EUROMAX", (s * .0595, 0, -.02), .075, gold, (s, 0, 0), font=INTER, width=.33)
    box((.01, .100, -.16), (.09, .065, .012), kit, .004, Matrix.Rotation(-.5, 3, "X"))
    limb((.03, .06, -.10), (.03, .34, -.18), .006, .003, kit, 6)
    part("Camera")
    limb((0, 0, 0), (0, 0, .27), .058, .049, navy)
    part("Upper")
    limb((0, 0, 0), (0, 0, .27), .047, .037, navy)
    part("Fore")
    ball((0, 0, 0), (.044, .040, .048), kit, 14, 10)
    part("Hand")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "tv_operator.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
    print("tv_operator.glb", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in parts})


car()
passenger()
operator()


# ------------------------------------------------------------------ TV helicopter
def helicopter():
    """Light camera helicopter; rotors are exported as objects of their own so they can turn."""
    reset()
    navy = mat("Heli navy", (.095, .16, .41), .35)
    red = mat("Heli red", (.84, .12, .18), .35)
    gold = mat("Heli gold", (.965, .76, .12), .45)
    glass = mat("Heli glass", (.10, .14, .18), .1)
    dark = mat("Heli dark", (.05, .055, .06), .5)
    ball((0, 1.75, .55), (.92, .95, 1.55), navy, 28, 18)
    ball((0, 1.90, 1.05), (.80, .74, 1.12), glass, 26, 16)
    limb((0, 2.05, -.6), (0, 2.35, -5.2), .46, .13, navy, 16)
    box((0, 2.95, -5.25), (.07, 1.35, .62), red, .03, Matrix.Rotation(-.35, 3, "X"))
    box((0, 2.35, -4.5), (1.7, .06, .42), red, .02)
    limb((0, 2.55, .2), (0, 3.05, .2), .20, .09, dark, 12)
    box((0, 1.62, .55), (1.87, .20, 1.7), red, .06)
    text("EUROMAX", (.955, 1.62, .45), .36, gold, (1, 0, 0), font=INTER, width=1.6)
    text("EUROMAX", (-.955, 1.62, .45), .36, gold, (-1, 0, 0), font=INTER, width=1.6)
    for s in (-1, 1):
        limb((s * .95, .28, -1.0), (s * .95, .28, 1.9), .045, .045, dark, 8)
        limb((s * .95, .28, 1.9), (s * .95, .50, 2.25), .045, .035, dark, 8)
        for z in (-.35, 1.15):
            limb((s * .55, 1.05, z), (s * .95, .28, z), .035, .035, dark, 8)
    ball((0, .82, 1.75), (.23, .23, .23), dark)
    tube((0, .80, 1.97), .09, .10, glass, "z", 16, .004)
    export("tv_helicopter.glb", "TvHelicopter")


helicopter()
