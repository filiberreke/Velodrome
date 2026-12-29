"""
build_crowd_weather.py - the standing public of build_crowd.py in other clothes: for rain
(coats, hoods, umbrellas) and for snow (thick jackets, bobble hats, scarves, gloves).
Run:  blender -b -P build_crowd_weather.py      (or a python with the bpy module)
Output: ../out/crowd_weather.glb - e.g. stand_m_relaxed_rain_lod0, stand_m_relaxed_snow_lod1
Every variant keeps the origin, the sex and (without an umbrella) the pose of its dry
version, so crowd_kit.gd can swap the mesh of a MultiMesh and leave the people where they are.
"""
import bpy, math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from vlib import *
from people import build_person, pose_joints, Head, self_hair, scarf, lathe
from build_crowd import VARIANTS

OUT = os.environ.get("CROWD_OUT", os.path.join(HERE, "..", "out"))

STRIPES = (ACCENT, WHITE)
# Who holds an umbrella: crowd_kit.gd keeps the same list (UMBRELLAS) for the distance version.
RAIN = {
    "stand_m_relaxed": dict(pose="stand_umbrella", hem=0.16),
    "stand_f_phone":   dict(pose="stand_umbrella_phone", hem=0.22, panels=STRIPES),
    "stand_f_talk":    dict(pose="stand_umbrella", hem=0.34),
    "stand_f_relaxed": dict(pose="stand_umbrella", hem=0.22, panels=STRIPES),
    "stand_f_drink":   dict(hat="hood", hem=0.36),
    "stand_m_cheer":   dict(hat="hood", hem=0.30, acc=[]),
    "stand_m_clap":    dict(hat="hood", hem=0.34, hair="short"),
    "stand_m_drink":   dict(hat="hood", hem=0.26),
    "stand_m_rail":    dict(hat="hood", hem=0.26),
    "stand_f_rail":    dict(hat="hood", hem=0.32),
}
SNOW = {
    "stand_m_relaxed": dict(acc=["scarf"], hem=0.14),
    "stand_f_phone":   dict(acc=[], hem=0.20),
    "stand_f_talk":    dict(acc=["scarf"], hem=0.42, hair="long"),
    "stand_f_relaxed": dict(acc=["scarf"], hem=0.16),
    "stand_f_drink":   dict(acc=["scarf"], hem=0.30),
    "stand_m_cheer":   dict(acc=["scarf"], hem=0.14, hair="short"),
    "stand_m_clap":    dict(acc=[], hem=0.18, hair="short"),
    "stand_m_drink":   dict(acc=["scarf"], hem=0.16),
    "stand_m_rail":    dict(acc=[], hem=0.14),
    "stand_f_rail":    dict(acc=["scarf"], hem=0.20),
}

def clothes(name, weather):
    spec = dict(VARIANTS[name], top="coat", bottom="jeans")
    if weather == "rain":
        spec.update(bulk=1.07, boots=ACCENT2 if spec["sex"] == "f" else DARK, **RAIN[name])
    else:
        spec.update(bulk=1.17, boots=PUPIL, hat="beanie", gloves=ACCENT2 if spec["sex"] == "f" else DARK, bobble=WHITE if spec["sex"] == "f" else ACCENT2)
        spec.update(SNOW[name])
    return spec

def wrap(sex, piece):
    """One loose piece of clothing in the space of a standing person, for the named figures (tour_kit.gd)."""
    J = pose_joints(dict(sex=sex, pose="stand_relaxed")); dm = J["dm"]; mb = MB()
    if piece in ("beanie", "hood"): self_hair(Head(mb, J, 0), dict(hair="none", hat=piece, bobble=WHITE))
    elif piece == "scarf": scarf(mb, J, 0, True)
    else:   # a thin poncho over everything, wide enough for the arms
        top, hem = J["NECK_T"].z - 0.03, J["PELV"].z - 0.14
        rings = [(0.375, hem), (0.355, hem + 0.16), (0.325, J["CHEST"].z), (0.265, J["UCHEST"].z + 0.02), (0.15, J["UCHEST"].z + 0.075), (0.075, top)]
        lathe(mb, Matrix(), rings, TOP, "chest", 32, depth=0.70)
        for v in mb.v:
            fold = 1.0 + 0.045 * math.cos(math.atan2(v.y, v.x) * 9.0) * max(0.0, min(1.0, (top - v.z) / (top - hem)))
            v.x *= fold; v.y = v.y * fold - 0.01
    return mb

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for weather, cast in (("rain", RAIN), ("snow", SNOW)):
        for name in cast:
            for lod in (0, 1):
                mb, J, B = build_person(clothes(name, weather), lod)
                if weather == "rain":
                    # A raincoat has its own shiny region; under an umbrella a plain jacket will do.
                    if clothes(name, weather).get("hat") == "hood": mb.ft = [COAT if tag == TOP else tag for tag in mb.ft]
                ob = build_object(mb, f"{name}_{weather}_lod{lod}", mode="regions")
                # The shader recognises an umbrella by UV.y (0.8 in Godot, which counts from the top).
                uv = ob.data.uv_layers[0]
                for i in getattr(mb, "umbrella", ()):
                    for corner in ob.data.polygons[i].loop_indices: uv.data[corner].uv.y = 0.2
                print("TRIS", ob.name, mb.tris())
    for sex in "fm":
        for piece in ("beanie", "scarf", "hood", "poncho"): build_object(wrap(sex, piece), f"wrap_{sex}_{piece}", mode="regions")
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "crowd_weather.glb"), export_format='GLB',
                              export_animations=False, export_yup=True, export_apply=False, export_normals=True)
    print("exported", os.path.join(OUT, "crowd_weather.glb"))
