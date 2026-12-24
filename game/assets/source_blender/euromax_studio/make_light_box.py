"""Dunt euromax_cycling_box.glb uit voor alle shots die geen close-up zijn.

    python make_light_box.py [bron.glb]      (pip install bpy numpy)

Enkel de driehoeken van het grote samengevoegde object veranderen. Materialen, mondanimaties, glas en namen blijven gelijk.
Uitvoer: game/assets/broadcast/euromax_cycling_box.glb. De volledige versie komt uit build_commentary_box.py.
"""
import json, struct, sys
from pathlib import Path
import numpy as np, bpy
TARGET = Path(__file__).resolve().parents[2] / "broadcast/euromax_cycling_box.glb"
# Materiaal -> aandeel dat overblijft. "vlak" = platte letters en panelen: vlakke stukken samenvoegen.
KEEP = {"White logo": "letters", "Red": "vlak", "Rubber": 0.55, "Navy trousers": 0.12, "Shoes": 0.10, "Shirt": 0.22, "Skin.001": 0.22, "Ear accent": 0.16, "Eye white.001": 0.30,
        "Shaved scalp": 0.12, "Short hair stubble": "minder", "Headset": 0.20, "Bottle green": 0.40, "Lanyard": 0.6, "Blue LED": 0.35, "Teeth.001": 0.5, "Screen": 0.6}
TYPES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}; SIZE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

def thin(V, N, T, how):
    if how == "minder":                    # losse haarstreepjes: één op drie, iets groter
        q = T.reshape(-1, 2, 3); q = q[::3]; ids = q.reshape(len(q), -1); c = V[ids].mean(1, keepdims=True); P = c + (V[ids] - c) * 1.6
        return P.reshape(-1, 3).astype(np.float32), N[ids].reshape(-1, 3), np.arange(ids.size, dtype=np.uint32)
    key, first, inv = np.unique(np.round(V, 5), axis=0, return_index=True, return_inverse=True); F = inv.ravel()[T]; F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
    me = bpy.data.meshes.new("m"); me.from_pydata(V[first].tolist(), [], F.tolist()); me.validate(); ob = bpy.data.objects.new("m", me); bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("d", "DECIMATE")
    if how in ("vlak", "letters"): m.decimate_type = "DISSOLVE"; m.angle_limit = np.radians(12)
    else: m.ratio = how
    if how == "letters": k = ob.modifiers.new("e", "DECIMATE"); k.ratio = 0.5
    em = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    em.polygons.foreach_set("use_smooth", [True] * len(em.polygons)); em.set_sharp_from_angle(angle=np.radians(38)); em.calc_loop_triangles()
    P = np.array([v.co[:] for v in em.vertices], np.float32); L = np.array([l.vertex_index for l in em.loops]); C = np.array([n.vector[:] for n in em.corner_normals], np.float32); Q = np.array([t.loops[:] for t in em.loop_triangles])
    k = np.c_[L, np.round(C * 100)]; _, a, i = np.unique(k, axis=0, return_index=True, return_inverse=True); bpy.data.objects.remove(ob)
    return P[L[a]], C[a], i.ravel()[Q].astype(np.uint32).ravel()

def main(src):
    d = Path(src).read_bytes(); n = struct.unpack("<I", d[12:16])[0]; j = json.loads(d[20:20 + n]); raw = d[28 + n:]
    def get(i):
        a = j["accessors"][i]; w = SIZE[a["type"]]
        def read(view, ctype, count, extra=0): return np.frombuffer(raw, TYPES[ctype], count, j["bufferViews"][view].get("byteOffset", 0) + extra)
        out = read(a["bufferView"], a["componentType"], a["count"] * w, a.get("byteOffset", 0)).reshape(-1, w) if "bufferView" in a else np.zeros((a["count"], w), TYPES[a["componentType"]])
        if "sparse" in a:
            q = a["sparse"]; out = out.copy(); ids = read(q["indices"]["bufferView"], q["indices"]["componentType"], q["count"], q["indices"].get("byteOffset", 0))
            out[ids] = read(q["values"]["bufferView"], a["componentType"], q["count"] * w, q["values"].get("byteOffset", 0)).reshape(-1, w)
        return out
    new = bytearray(); views, accs, moved = [], [], {}
    def put(arr, like=None, **extra):
        while len(new) % 4: new.append(0)
        views.append({"buffer": 0, "byteOffset": len(new), "byteLength": arr.nbytes, **({"target": extra.pop("target")} if "target" in extra else {})}); new.extend(arr.tobytes())
        e = dict(like) if like else {}; e.update(extra); e["bufferView"] = len(views) - 1; e.pop("byteOffset", None); accs.append(e); return len(accs) - 1
    def keep(i):
        if i not in moved:
            a = {k: v for k, v in j["accessors"][i].items() if k != "sparse"}; t = j["bufferViews"][a["bufferView"]].get("target") if "bufferView" in a else None; moved[i] = put(get(i), a, **({"target": t} if t else {}))
        return moved[i]
    before = after = 0
    for me in j["meshes"]:
        for p in me["primitives"]:
            name = j["materials"][p["material"]]["name"]; T = get(p["indices"]).reshape(-1, 3).astype(np.int64); before += len(T)
            if len(me["primitives"]) > 5 and name in KEEP:
                P, N, I = thin(get(p["attributes"]["POSITION"]).copy(), get(p["attributes"]["NORMAL"]).copy(), T, KEEP[name]); print(f"  {name:20s}{len(T):7d} ->{len(I) // 3:7d}")
                p["attributes"] = {"POSITION": put(P.astype(np.float32), target=34962, componentType=5126, count=len(P), type="VEC3", min=P.min(0).tolist(), max=P.max(0).tolist()),
                                   "NORMAL": put(N.astype(np.float32), target=34962, componentType=5126, count=len(N), type="VEC3")}
                p["indices"] = put(I, target=34963, componentType=5125, count=len(I), type="SCALAR"); after += len(I) // 3
            else:
                p["attributes"] = {k: keep(v) for k, v in p["attributes"].items() if k != "TEXCOORD_0" or len(me["primitives"]) <= 5}; p["indices"] = keep(p["indices"]); after += len(T)
                if "targets" in p: p["targets"] = [{k: keep(v) for k, v in t.items()} for t in p["targets"]]
    for a in j.get("animations", []):
        for s in a["samplers"]: s["input"] = keep(s["input"]); s["output"] = keep(s["output"])
    j["bufferViews"], j["accessors"] = views, accs
    while len(new) % 4: new.append(0)
    j["buffers"] = [{"byteLength": len(new)}]; js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    TARGET.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(new)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(new), b"BIN\0") + bytes(new))
    print(f"driehoeken {before} -> {after}, bestand {len(d) // 1024} -> {TARGET.stat().st_size // 1024} kB")

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True); main(sys.argv[1] if len(sys.argv) > 1 else TARGET)
