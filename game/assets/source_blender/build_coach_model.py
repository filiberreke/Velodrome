"""
Bouwt de trackcoach met lapbord voor Velodrome (achtervolging / ploegenachtervolging).

Houding: gehurkt langs de kant, rechterarm gestrekt met het bord naar de baan,
linkerhand op de knie. Vrouwelijk karakter, rustig en zelfverzekerd: blonde bob,
wayfarer-zonnebril, navy hoodie met Vélodrome-wordmark, zwarte broek, witte sneakers,
glimlach in de stijl van de commentatoren (donkere halvemaan + zachte onderlip).

Uitvoer: game/assets/coach/coach_lapboard.glb
Bron:    coach/coach_logo.png (uitsnede van game/assets/branding/velodrome_wordmark.png)
Draaien:  blender -b --python build_coach_model.py -- --preview
          (of python3 met het bpy-pakket; --preview rendert ook een controle-PNG)

Conventies zoals build_stayer_motor.py: -Y is de voorkant, oorsprong op de grond
tussen de voeten, meter als eenheid.
Eén mesh per materiaal (weinig draw calls). Het lapbord-scherm is een apart object
'LapBoard_Screen' zodat het spel de rondetijd als Label3D erop kan zetten.
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_GLB = os.path.normpath(os.path.join(HERE, "..", "coach", "coach_lapboard.glb"))
PREVIEW_PNG = os.path.join(HERE, "coach_preview.png")
# uitgesneden + verkleinde kopie van game/assets/branding/velodrome_wordmark.png
LOGO_PNG = os.path.join(HERE, "coach", "coach_logo.png")


# ---------------------------------------------------------------- materialen
def make_materials():
    def mat(name, rgba, rough=0.6, emit=None, emit_strength=0.0, metal=0.0):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if emit is not None:
            bsdf.inputs["Emission Color"].default_value = emit
            bsdf.inputs["Emission Strength"].default_value = emit_strength
        m.diffuse_color = rgba
        return m

    def logo_mat():
        """Vélodrome-wordmark (game/assets/branding) als alpha-clip decal."""
        m = bpy.data.materials.new("velodrome_logo")
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(LOGO_PNG)
        tex.interpolation = "Linear"
        clip = nt.nodes.new("ShaderNodeMath")
        clip.operation = "GREATER_THAN"
        clip.inputs[1].default_value = 0.5
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Alpha"], clip.inputs[0])
        nt.links.new(clip.outputs[0], bsdf.inputs["Alpha"])
        bsdf.inputs["Roughness"].default_value = 0.6
        return m

    return {
        "skin": mat("skin", (0.80, 0.58, 0.46, 1), 0.55),
        "hair": mat("hair", (0.86, 0.70, 0.42, 1), 0.5),          # blond
        "hoodie": mat("hoodie", (0.035, 0.05, 0.14, 1), 0.75),     # navy
        "accent": mat("accent", (0.25, 0.62, 0.85, 1), 0.5),       # lichtblauw
        "string": mat("string", (0.85, 0.86, 0.88, 1), 0.6),
        "pants": mat("pants", (0.025, 0.025, 0.03, 1), 0.8),
        "shoes": mat("shoes", (0.92, 0.92, 0.89, 1), 0.5),
        "sole": mat("sole", (0.70, 0.70, 0.68, 1), 0.6),
        "frame": mat("frame", (0.015, 0.015, 0.015, 1), 0.3),
        "lens": mat("lens", (0.05, 0.06, 0.07, 1), 0.05, metal=0.8),
        "lips": mat("lips", (0.48, 0.245, 0.165, 1), 0.55),       # 'Soft lip' commentatoren
        "mouth": mat("mouth", (0.012, 0.009, 0.008, 1), 0.75),    # 'Eye and mouth'
        "logo": logo_mat(),
        "board_frame": mat("board_frame", (0.03, 0.03, 0.035, 1), 0.35),
        "board_screen": mat("board_screen", (0.01, 0.01, 0.012, 1), 0.15,
                            emit=(1.0, 1.0, 1.0, 1), emit_strength=0.0),
    }


# ---------------------------------------------------------------- bmesh-bouwer
class Builder:
    """Verzamelt primitieven in één bmesh; elk vlak krijgt een materiaalslot."""

    def __init__(self):
        self.bm = bmesh.new()
        self.slots = []
        self.joints = {}   # (punt, materiaal) -> straal, om dubbele bolletjes te vermijden
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def _tag(self, n0, mat, smooth):
        if mat not in self.slots:
            self.slots.append(mat)
        idx = self.slots.index(mat)
        for f in list(self.bm.faces)[n0:]:
            f.material_index = idx
            f.smooth = smooth

    @staticmethod
    def _xf(center, rot=None, scale=(1, 1, 1)):
        r = rot.to_4x4() if rot is not None else Matrix.Identity(4)
        return Matrix.Translation(Vector(center)) @ r @ Matrix.Diagonal(Vector(scale)).to_4x4()

    def ellipsoid(self, center, radii, mat, smooth=True, segs=24, rings=12, rot=None):
        n0 = len(self.bm.faces)
        bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings,
                                  radius=1.0, matrix=self._xf(center, rot, radii))
        self._tag(n0, mat, smooth)

    def box(self, center, size, mat, smooth=False):
        n0 = len(self.bm.faces)
        bmesh.ops.create_cube(self.bm, size=1.0, matrix=self._xf(center, scale=size))
        self._tag(n0, mat, smooth)

    def limb(self, p0, p1, r0, r1=None, mat=None, segs=18):
        """Afgeronde buis van p0 naar p1 (cilinder met bolletjes op de gewrichten)."""
        p0, p1 = Vector(p0), Vector(p1)
        r1 = r0 if r1 is None else r1
        d = p1 - p0
        length = d.length
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        n0 = len(self.bm.faces)
        bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs,
                              radius1=r0, radius2=r1, depth=length,
                              matrix=Matrix.Translation((p0 + p1) / 2) @ rot)
        self._tag(n0, mat, True)
        for p, r in ((p0, r0), (p1, r1)):
            key = (round(p.x, 3), round(p.y, 3), round(p.z, 3), mat.name)
            if self.joints.get(key, 0.0) >= r * 0.92:
                continue          # er zit al een (even groot) bolletje
            self.joints[key] = max(r, self.joints.get(key, 0.0))
            self.ellipsoid(p, (r, r, r), mat, segs=segs, rings=segs // 2)

    def surface_patch(self, top, bot, to_world, mat, n=16):
        """Dunne strook die het oppervlak volgt: top(t)/bot(t) geven (x, z) voor t in -1..1,
        to_world(x, z) projecteert op het gezicht. Gesloten randen, smooth shading."""
        n0 = len(self.bm.faces)
        rows = []
        for i in range(n + 1):
            t = -1 + 2 * i / n
            (xt, zt), (xb, zb) = top(t), bot(t)
            rows.append((self.bm.verts.new(to_world(xt, zt)), self.bm.verts.new(to_world(xb, zb))))
        for (a0, b0), (a1, b1) in zip(rows, rows[1:]):
            if a0 is b0 or a1 is b1:
                continue
            self.bm.faces.new((a0, a1, b1, b0))
        self._tag(n0, mat, True)

    def uv_patch(self, to_world, mat, nu=24, nv=6):
        """Raster met UV 0..1; to_world(u, v) geeft het punt (v=1 boven)."""
        n0 = len(self.bm.faces)
        grid = [[self.bm.verts.new(to_world(i / nu, j / nv)) for i in range(nu + 1)]
                for j in range(nv + 1)]
        for j in range(nv):
            for i in range(nu):
                f = self.bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
                for loop, (du, dv) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                    loop[self.uv].uv = ((i + du) / nu, (j + dv) / nv)
        self._tag(n0, mat, True)

    def to_object(self, name):
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        for m in self.slots:
            mesh.materials.append(m)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


# ---------------------------------------------------------------- de coach
def lerp(a, b, t):
    return Vector(a) + (Vector(b) - Vector(a)) * t


LEAN = math.radians(15)                     # bovenlijf licht voorover
TORSO_C = Vector((0.0, 0.02, 0.70))
TORSO_R = (0.19, 0.13, 0.26)
HEAD_C = Vector((0.0, -0.10, 1.14))
HEAD_R = (0.115, 0.12, 0.125)


def torso_front(x, z_local, out=0.008):
    """Punt op de voorkant van de romp (lokale coördinaten), naar wereld."""
    rx, ry, rz = TORSO_R
    t = max(0.0, 1 - (x / rx) ** 2 - (z_local / rz) ** 2)
    local = Vector((x, -(ry * math.sqrt(t) + out), z_local))
    return TORSO_C + Matrix.Rotation(LEAN, 3, "X") @ local


def head_front(x, z, out=0.002):
    """Punt op het gezicht (voorkant van het hoofd) op hoogte z."""
    rx, ry, rz = HEAD_R
    t = max(0.0, 1 - (x / rx) ** 2 - ((z - HEAD_C.z) / rz) ** 2)
    return Vector((x, HEAD_C.y - ry * math.sqrt(t) - out, z))


def build_coach(M):
    b = Builder()
    lean = Matrix.Rotation(LEAN, 3, "X")

    # --- romp: hoodie over bekken, broek eronder
    b.ellipsoid((0.0, 0.10, 0.43), (0.17, 0.14, 0.10), M["pants"])
    b.ellipsoid((0.0, 0.07, 0.50), (0.185, 0.145, 0.10), M["hoodie"])   # boord
    b.ellipsoid(TORSO_C, TORSO_R, M["hoodie"], rot=lean)
    # capuchon op de rug
    b.ellipsoid((0.0, 0.09, 0.97), (0.15, 0.09, 0.085), M["hoodie"], rot=lean)
    # koordjes van de capuchon
    for x in (-0.035, 0.035):
        pts = [torso_front(x, z) for z in (0.205, 0.18, 0.155, 0.135)]
        for p0, p1 in zip(pts, pts[1:]):
            b.limb(p0, p1, 0.006, mat=M["string"], segs=6)
    # Vélodrome-wordmark midden op de borst, onder de koordjes
    LOGO_W, LOGO_ASPECT, LOGO_Z = 0.26, 3.556, 0.078
    b.uv_patch(lambda u, v: torso_front((u - 0.5) * LOGO_W,
                                        LOGO_Z + (v - 0.5) * LOGO_W / LOGO_ASPECT, out=0.0025),
               M["logo"])

    # --- hals en hoofd
    b.limb((0.0, -0.04, 0.93), (0.0, -0.08, 1.04), 0.05, mat=M["skin"])
    b.ellipsoid(HEAD_C, HEAD_R, M["skin"])
    b.ellipsoid(head_front(0.0, 1.115, out=-0.004), (0.016, 0.018, 0.022), M["skin"])  # neus
    # glimlach zoals de commentatoren: donkere halvemaan die het gezicht volgt,
    # met een zachte onderlip eronder (maten x0,46 t.o.v. hun grotere hoofd)
    MW, MZ = 0.034, 1.078
    arc = lambda t: 1 - t * t
    b.surface_patch(lambda t: (MW * t, MZ - 0.0065 * arc(t)),
                    lambda t: (MW * t, MZ - 0.0098 * arc(t)),
                    lambda x, z: head_front(x, z, out=0.0023), M["mouth"], n=24)
    b.surface_patch(lambda t: (MW * 0.9 * t, MZ - 0.0108 * arc(t)),
                    lambda t: (MW * 0.9 * t, MZ - 0.0108 * arc(t) - 0.0024 * arc(t) ** 0.5),
                    lambda x, z: head_front(x, z, out=0.0018), M["lips"], n=24)

    # --- haar: blonde bob tot op de schouders, zijscheiding met lok
    b.ellipsoid((0.0, -0.075, 1.19), (0.125, 0.135, 0.128), M["hair"])   # kruin
    b.ellipsoid((0.0, -0.03, 1.12), (0.138, 0.115, 0.13), M["hair"])     # bob
    b.ellipsoid((0.035, -0.15, 1.235), (0.10, 0.07, 0.04), M["hair"],
                rot=Matrix.Rotation(math.radians(-12), 3, "Y"))          # lok

    # --- zonnebril (wayfarer): zwart montuur, donkere spiegelglazen
    for x in (-0.048, 0.048):
        p = head_front(x, 1.16)
        b.ellipsoid(p + Vector((0, -0.002, 0.002)), (0.054, 0.008, 0.036), M["frame"])
        b.ellipsoid(p + Vector((0, -0.007, 0.0)), (0.046, 0.006, 0.029), M["lens"])
        side = 1 if x > 0 else -1
        b.limb((side * 0.10, -0.19, 1.17), (side * 0.12, -0.06, 1.16), 0.006,
               mat=M["frame"], segs=6)
    b.limb(head_front(-0.008, 1.172, out=0.01), head_front(0.008, 1.172, out=0.01),
           0.006, mat=M["frame"], segs=6)

    # --- benen: links (+X) voorste been, rechts (-X) dieper gehurkt
    legs = [
        dict(hip=(0.11, 0.08, 0.44), knee=(0.17, -0.26, 0.50),
             ankle=(0.15, -0.05, 0.08), toe=(0.15, -0.25, 0.04)),
        dict(hip=(-0.11, 0.08, 0.44), knee=(-0.18, -0.20, 0.30),
             ankle=(-0.17, 0.18, 0.08), toe=(-0.17, -0.02, 0.04)),
    ]
    for leg in legs:
        hip, knee, ankle, toe = (Vector(leg[k]) for k in ("hip", "knee", "ankle", "toe"))
        b.limb(hip, knee, 0.095, 0.075, mat=M["pants"])
        b.limb(knee, ankle, 0.072, 0.056, mat=M["pants"])
        # witte sneaker: bovenwerk + zool
        length = abs(ankle.y - toe.y) + 0.08
        cy = (ankle.y + toe.y) / 2
        b.ellipsoid((ankle.x, cy, 0.06), (0.056, length / 2, 0.05), M["shoes"])
        b.ellipsoid((ankle.x, cy, 0.016), (0.062, length / 2 + 0.006, 0.016), M["sole"])

    # --- armen in hoodiemouwen
    def arm(sh, el, wr, hand_c, hand_r):
        sh, el, wr = Vector(sh), Vector(el), Vector(wr)
        b.limb(sh, el, 0.075, 0.062, mat=M["hoodie"])
        b.limb(el, wr, 0.062, 0.052, mat=M["hoodie"])
        b.limb(lerp(el, wr, 0.88), wr, 0.056, 0.056, mat=M["hoodie"])   # boord
        b.ellipsoid(hand_c, hand_r, M["skin"])

    # rechterarm (-X): gestrekt naar de baan met het lapbord
    arm(sh=(-0.19, -0.03, 0.90), el=(-0.30, -0.25, 0.80), wr=(-0.30, -0.47, 0.78),
        hand_c=(-0.31, -0.50, 0.76), hand_r=(0.05, 0.035, 0.06))
    # linkerarm (+X): hand rust op de knie
    arm(sh=(0.19, -0.03, 0.90), el=(0.33, -0.08, 0.66), wr=(0.20, -0.25, 0.62),
        hand_c=(0.18, -0.28, 0.59), hand_r=(0.045, 0.05, 0.035))

    # --- lapbord: frame, scherm apart (naar -Y gericht, voor de renner)
    board_c = Vector((-0.31, -0.56, 0.80))
    b.box(board_c, (0.52, 0.035, 0.32), M["board_frame"])
    body = b.to_object("Coach_Body")

    s = Builder()
    s.box(board_c + Vector((0, -0.0175 - 0.00625, 0)), (0.46, 0.0125, 0.26), M["board_screen"])
    screen = s.to_object("LapBoard_Screen")
    return body, screen

# ---------------------------------------------------------------- export / preview
def export(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB",
                              use_selection=True, export_yup=True)
    print("GLB geschreven:", OUT_GLB)


def preview():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.render.resolution_x = 720
    scene.render.resolution_y = 1080
    scene.render.film_transparent = False
    scene.render.filepath = PREVIEW_PNG

    world = bpy.data.worlds.new("Preview")
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.55, 0.60, 0.65, 1.0)
    bg.inputs[1].default_value = 1.0
    scene.world = world

    scene.view_settings.view_transform = "Standard"

    key = bpy.data.lights.new("key", "AREA")
    key.energy = 250
    key.size = 2.5
    key_o = bpy.data.objects.new("key", key)
    key_o.location = (1.2, -2.2, 2.4)
    key_o.rotation_euler = (Vector((0, -0.2, 0.7)) - key_o.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(key_o)

    floor = bpy.data.meshes.new("floor")
    floor.from_pydata([(-2, -2, 0), (2, -2, 0), (2, 2, 0), (-2, 2, 0)], [], [(0, 1, 2, 3)])
    fm = bpy.data.materials.new("floor")
    fm.diffuse_color = (0.75, 0.62, 0.45, 1)
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.75, 0.62, 0.45, 1)
    floor.materials.append(fm)
    fo = bpy.data.objects.new("floor", floor)
    bpy.context.collection.objects.link(fo)

    cam_data = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_data)
    view = os.environ.get("COACH_VIEW", "front")
    cam.location = {"front": (0.9, -2.6, 0.95), "side": (2.6, -0.3, 0.8),
                    "face": (0.12, -0.75, 1.14)}[view]
    target = Vector((0.0, -0.10, 1.13)) if view == "face" else Vector((-0.08, -0.22, 0.68))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam)
    scene.camera = cam
    scene.render.filepath = PREVIEW_PNG.replace(".png", f"_{view}.png")

    bpy.ops.render.render(write_still=True)
    print("Preview geschreven:", scene.render.filepath)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = make_materials()
    body, screen = build_coach(M)
    export([body, screen])
    if "--preview" in sys.argv:
        preview()


if __name__ == "__main__":
    main()
