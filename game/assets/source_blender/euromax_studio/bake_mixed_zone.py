"""Bakt de mixed-zonetent met logowand als één achtergrondafbeelding voor de stand-ups (Cycles).

    python bake_mixed_zone.py [samples]        (na build_reporter.py)

De reporter staat onzichtbaar in de scène, zodat haar schaduw op de wand valt.
CAMERA en SEAT zijn gelijk aan SHOTS["reporter"] en de stoel van de reporter in presenter_set.gd (daar 10 m opzij).
Uitvoer: game/euromax/presenters/set_reporter.png.
"""
import sys, math, tempfile
from pathlib import Path
import bpy
from mathutils import Vector
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent; GAME = HERE.parents[2]; OUT = GAME / "euromax/presenters"; BOARDS = GAME / "assets/boarding"
G = lambda p: Vector((p[0], -p[2], p[1]))                  # Godot -> Blender
CAMERA = ((0.0, 1.34, 2.55), (0.0, 1.22, 0.0), 30.0)       # positie, kijkpunt, verticale hoek
SEAT = (-0.22, 0.0, 0.0)
WALL_W, WALL_H, PX = 3.0, 2.3, 900                          # meter, meter, pixels per meter

def wall_image(path):
    """Afwisselend Vélodrome, Wielerpraat, She Rides en EuroMax Cycling op een witte wand."""
    board = lambda f: Image.open(BOARDS / f).convert("RGB")
    she = Image.open(HERE / "she_rides.jpg").convert("RGB")
    # breed vak: de tekening links, de naam groot ernaast, iets dieper van kleur zodat het op tv leesbaar blijft
    bg = she.getpixel((4, 4)); deep = lambda im: Image.eval(im.convert("L"), lambda v: max(0, min(255, int((218 - v) * 4.5))))
    pod = Image.new("RGB", (900, 300), bg); ink = Image.new("RGB", (900, 300), (172, 62, 112))
    mask = Image.new("L", (900, 300), 0)
    mask.paste(deep(she.crop((0, 0, 300, 236)).resize((340, 267), Image.LANCZOS)), (20, 18))
    mask.paste(deep(she.crop((48, 244, 240, 282)).resize((520, 103), Image.LANCZOS)), (362, 100))
    pod = Image.composite(ink, pod, mask)
    euro = board("euromax-boarding.png"); euro = euro.crop((0, 0, euro.width, int(euro.height * 0.945)))   # zonder de rode onderrand
    logos = [board("velodrome-boarding-licht.png"), board("wielerpraat-boarding.png"), pod, euro]
    img = Image.new("RGB", (int(WALL_W * PX), int(WALL_H * PX)), (236, 237, 240))
    w, h, gap = int(0.44 * PX), int(0.147 * PX), int(0.035 * PX)
    tiles = [l.resize((w, h), Image.LANCZOS) for l in logos]
    d = ImageDraw.Draw(img)
    for row in range(int(img.height / (h + gap)) + 1):
        for col in range(-1, int(img.width / (w + gap)) + 2):
            x = col * (w + gap) + (row % 2) * (w + gap) // 2; y = row * (h + gap) + gap
            img.paste(tiles[(col + row * 2) % 4], (x, y))
            d.rectangle([x, y, x + w - 1, y + h - 1], outline=(196, 199, 206), width=2)
    img.save(path)

def material(name, color, rough=0.75, emit=0.0, image=None):
    m = bpy.data.materials.new(name); m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]; p.inputs["Base Color"].default_value = (*color, 1); p.inputs["Roughness"].default_value = rough
    p.inputs["Specular IOR Level"].default_value = 0.15
    if emit: p.inputs["Emission Color"].default_value = (*color, 1); p.inputs["Emission Strength"].default_value = emit
    if image:
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(str(image)); t.extension = "EXTEND"
        m.node_tree.links.new(t.outputs["Color"], p.inputs["Base Color"])
    return m

def mesh(name, pts, faces, mat, uv=None):
    me = bpy.data.meshes.new(name); me.from_pydata([G(p) for p in pts], [], faces); me.update(); me.materials.append(mat)
    if uv:
        layer = me.uv_layers.new()
        for loop in me.loops: layer.data[loop.index].uv = uv[loop.vertex_index]
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o

def rod(a, b, r, mat):
    a, b = G(a), G(b); d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.object; o.rotation_euler = d.to_track_quat("Z", "Y").to_euler(); o.data.materials.append(mat)

def main(samples):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    wall_png = Path(tempfile.mkdtemp()) / "wall.png"; wall_image(wall_png)
    back = -0.85
    # de wand, licht golvend als gespannen doek
    N = 60; pts, uv, faces = [], [], []
    for i in range(N + 1):
        t = i / N; x = -1.45 + 2.9 * t; z = back + 0.006 * math.sin(t * 37)
        pts += [(x, 0.0, z), (x, 2.20, z)]; uv += [(t, 0.0), (t, 0.956)]
    for i in range(N): faces.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
    mesh("wall", pts, faces, material("wall", (1, 1, 1), 0.7, image=wall_png), uv)
    metal = material("metal", (0.45, 0.47, 0.5), 0.35); floor = material("floor", (0.03, 0.035, 0.05))
    # tentpalen
    for x in (-1.47, 1.47):
        rod((x, 0, back + 0.04), (x, 2.30, back + 0.04), 0.028, metal)
        rod((x, 0, -0.1), (x, 2.30, -0.1), 0.028, metal)
    mesh("floor", [(-5, 0, 2), (5, 0, 2), (5, 0, -7), (-5, 0, -7)], [(0, 1, 2, 3)], floor)
    # naast en boven de tent: donkere hal met onscherpe lampen
    mesh("hall", [(-6, -1, -6), (6, -1, -6), (6, 5, -6), (-6, 5, -6)], [(0, 1, 2, 3)], material("hall", (0.006, 0.011, 0.03), 1.0))
    import random
    rng = random.Random(4)
    for i in range(90):
        col = rng.choice([(1.0, 0.72, 0.38), (0.75, 0.86, 1.0), (1.0, 0.9, 0.7)])
        p = (rng.choice([-1, 1]) * rng.uniform(1.9, 4.2), rng.uniform(0.6, 3.4), rng.uniform(-5.6, -3.5))
        bpy.ops.mesh.primitive_uv_sphere_add(radius=rng.uniform(0.015, 0.045), location=G(p))
        bpy.context.object.data.materials.append(material("lamp", col, 1.0, emit=rng.uniform(2, 8)))
    # reporter: enkel schaduw
    before = set(sc.objects); bpy.ops.import_scene.gltf(filepath=str(OUT / "presenter_reporter.glb"))
    for o in set(sc.objects) - before:
        if o.parent is None: o.location = G(SEAT)
        o.visible_camera = False
    def area(p, t, size, watt, col):
        l = bpy.data.lights.new("a", "AREA"); l.energy = watt; l.size = size; l.color = col; o = bpy.data.objects.new("a", l); sc.collection.objects.link(o)
        o.location = G(p); o.rotation_euler = (G(t) - G(p)).to_track_quat("-Z", "Y").to_euler(); o.visible_camera = False
    area((-1.5, 2.2, 1.6), (-0.2, 1.1, back), 1.0, 34, (1.0, 0.94, 0.86))
    area((1.6, 1.8, 1.4), (0.3, 1.1, back), 1.0, 20, (0.88, 0.93, 1.0))
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.05, 0.07, 0.13, 1); bg.inputs[1].default_value = 0.8
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
    p, t, fov = CAMERA
    co.location = G(p); co.rotation_euler = (G(t) - G(p)).to_track_quat("-Z", "Y").to_euler()
    cam.sensor_fit = "VERTICAL"; cam.sensor_height = 24; cam.lens = 12 / math.tan(math.radians(fov / 2))
    cam.dof.use_dof = True; cam.dof.aperture_fstop = 2.8; cam.dof.focus_distance = (G(SEAT) + Vector((0, 0, 1.35)) - G(p)).length
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 4
    sc.render.resolution_x, sc.render.resolution_y = 1920, 1080; sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"; sc.render.filepath = str(OUT / "set_reporter.png")
    bpy.ops.render.render(write_still=True); print("gebakken set_reporter", flush=True)

if __name__ == "__main__": main(int(sys.argv[1]) if len(sys.argv) > 1 else 24)
