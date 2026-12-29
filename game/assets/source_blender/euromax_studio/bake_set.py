"""Bakt de EuroMax-cabine als achtergrondafbeelding voor de vaste camerastanden (Cycles).

    python bake_set.py [samples] [cabine.glb]        (na build_presenters.py; geef liefst de volledige cabine uit build_commentary_box.py mee)

De presentatoren staan onzichtbaar in de scène, zodat hun schaduw en weerkaatsing wel op bureau en wand vallen.
De camerastanden moeten gelijk zijn aan SHOTS in euromax/presenters/presenter_set.gd.
"""
import sys, math
from pathlib import Path
import numpy as np, bpy
from mathutils import Vector
GAME = Path(__file__).resolve().parents[3]; OUT = GAME / "euromax/presenters"
G = lambda p: Vector((p[0], -p[2], p[1]))                  # Godot -> Blender
SEAT = {"links": (-0.90, 0, 0), "rechts": (0.90, 0, 0)}
SHOTS = {   # positie, kijkpunt, verticale openingshoek, diafragma, scherpstelpunt, afgesneden voorgrond
    "links": ((-1.45, 1.62, 2.60), (-0.63, 1.70, 0.0), 26.0, 1.8, (-0.90, 1.70, 0.05), 2.00),
    "rechts": ((1.45, 1.62, 2.60), (0.63, 1.70, 0.0), 26.0, 1.8, (0.90, 1.70, 0.05), 2.00),
    "duo": ((0.0, 1.90, 3.10), (0.0, 1.62, -0.10), 30.6, 5.6, (0.0, 1.65, 0.0), 1.45),
}
ACTOR = ("Navy trousers", "Shoes", "Shirt", "Skin", "Lanyard", "Red accent", "Navy shirt pattern", "Ear accent", "Eye white", "Hazel iris", "Eye and mouth", "Teeth",
         "Brown hair", "Shaved scalp", "Short hair stubble", "Headset", "Bottle green")

def main(samples, box):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=str(box))
    for o in list(sc.objects):
        if o.type != "MESH": continue
        if "mouth" in o.name: bpy.data.objects.remove(o); continue
        if "glazing" in o.name and "Front" in o.name: bpy.data.objects.remove(o); continue
        me = o.data
        if len(me.materials) < 10: continue
        import bmesh
        bad = {i for i, m in enumerate(me.materials) if m.name.split(".")[0] in ACTOR}; bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in bad], context="FACES"); bm.to_mesh(me); bm.free()
    for m in bpy.data.materials:
        p = m.node_tree.nodes.get("Principled BSDF") if m.node_tree else None
        if p is None: continue
        n = m.name.split(".")[0]
        if n == "Warm LED": p.inputs["Emission Strength"].default_value = 5
        if n in ("Red", "White logo", "Gold"): p.inputs["Roughness"].default_value = 0.45; p.inputs["Metallic"].default_value = 0
        if n == "Navy enamel": p.inputs["Roughness"].default_value = 0.42; p.inputs["Metallic"].default_value = 0.1
    # presentatoren: enkel schaduw
    for who, pos in SEAT.items():
        before = set(sc.objects); bpy.ops.import_scene.gltf(filepath=str(OUT / f"presenter_{who}.glb"))
        for o in set(sc.objects) - before:
            if o.parent is None: o.location = G(pos)
            o.visible_camera = False
    def area(p, t, size, watt, col):
        l = bpy.data.lights.new("a", "AREA"); l.energy = watt; l.size = size; l.color = col; o = bpy.data.objects.new("a", l); sc.collection.objects.link(o)
        o.location = G(p); o.rotation_euler = (G(t) - G(p)).to_track_quat("-Z", "Y").to_euler(); o.visible_camera = False
    area((-1.6, 2.65, 1.5), (-0.6, 1.4, -0.2), 0.8, 30, (1.0, 0.93, 0.84)); area((1.8, 2.5, 1.5), (0.6, 1.4, -0.2), 0.8, 16, (0.86, 0.92, 1.0))
    for x in (-2.1, -0.7, 0.7, 2.1): area((x, 2.62, -1.15), (x, 1.2, -1.62), 0.12, 9, (0.72, 0.85, 1.0))
    area((0, 2.6, -0.6), (0, 1.9, -1.6), 0.9, 14, (1, 1, 1))
    w = bpy.data.worlds.new("w"); sc.world = w; bg = w.node_tree.nodes["Background"] if w.node_tree else None
    if bg: bg.inputs[0].default_value = (0.05, 0.08, 0.15, 1); bg.inputs[1].default_value = 0.6
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 6
    sc.render.resolution_x, sc.render.resolution_y = 1920, 1080; sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"; cam.sensor_fit = "VERTICAL"; cam.sensor_height = 24
    for name, (p, t, fov, stop, focus, clip) in SHOTS.items():
        co.location = G(p); co.rotation_euler = (G(t) - G(p)).to_track_quat("-Z", "Y").to_euler(); cam.lens = 12 / math.tan(math.radians(fov / 2)); cam.clip_start = clip
        cam.dof.use_dof = True; cam.dof.aperture_fstop = stop; cam.dof.focus_distance = (G(focus) - G(p)).length
        sc.render.filepath = str(OUT / f"set_{name}.png"); bpy.ops.render.render(write_still=True); print("gebakken", name, flush=True)

if __name__ == "__main__": main(int(sys.argv[1]) if len(sys.argv) > 1 else 20, sys.argv[2] if len(sys.argv) > 2 else GAME / "assets/broadcast/euromax_cycling_box.glb")
