"""Meshhulpjes en een kleine GLB-schrijver (posities, normalen, uv, uv2, kleur, tangent en vormen)."""
import json, struct
import numpy as np

def vertex_normals(V, T):
    n = np.zeros_like(V, dtype=np.float64)
    fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    for k in range(3): np.add.at(n, T[:, k], fn)
    return (n / np.maximum(np.linalg.norm(n, axis=1), 1e-15)[:, None]).astype(np.float32)

class Part:
    """Eén oppervlak: v, t, n, uv, uv2, col, tan, keys{naam: dV}."""
    def __init__(s, v, t, n=None, uv=None, uv2=None, col=None, tan=None, keys=None):
        s.v = np.asarray(v, np.float32); s.t = np.asarray(t, np.int64); N = len(s.v)
        s.n = vertex_normals(s.v, s.t) if n is None else np.asarray(n, np.float32)
        s.uv = np.zeros((N, 2), np.float32) if uv is None else np.asarray(uv, np.float32)
        s.uv2 = np.tile(np.float32([1, 0]), (N, 1)) if uv2 is None else np.asarray(uv2, np.float32)
        s.col = np.ones((N, 4), np.float32) if col is None else np.asarray(col, np.float32)
        if s.col.shape[1] == 3: s.col = np.c_[s.col, np.ones(N, np.float32)].astype(np.float32)
        s.tan = tan; s.keys = keys or {}

def merge(parts):
    names = sorted({k for p in parts for k in p.keys}); o = 0; T = []
    for p in parts: T.append(p.t + o); o += len(p.v)
    cat = lambda a: np.concatenate([getattr(p, a) for p in parts])
    tan = None
    if any(p.tan is not None for p in parts):
        tan = np.concatenate([p.tan if p.tan is not None else np.tile(np.float32([1, 0, 0, 1]), (len(p.v), 1)) for p in parts])
    keys = {k: np.concatenate([p.keys.get(k, np.zeros_like(p.v)) for p in parts]) for k in names}
    return Part(cat("v"), np.concatenate(T), cat("n"), cat("uv"), cat("uv2"), cat("col"), tan, keys)

def srgb(c):
    c = np.clip(c, 0, 1); return np.where(c > 0.0031308, 1.055 * c ** (1 / 2.4) - 0.055, 12.92 * c)

# Godot (Compatibility) leest puntkleuren als sRGB; daarom gaan ze zo in de GLB.
class Glb:
    def __init__(s):
        s.bin = bytearray(); s.j = {"asset": {"version": "2.0", "generator": "velodrome euromax_studio"}, "scene": 0, "scenes": [{"nodes": []}],
            "nodes": [], "meshes": [], "materials": [], "accessors": [], "bufferViews": [], "buffers": []}
    def acc(s, a, ctype, kind, target=None, mm=False):
        while len(s.bin) % 4: s.bin.append(0)
        d = a.tobytes(); bv = {"buffer": 0, "byteOffset": len(s.bin), "byteLength": len(d)}
        if target: bv["target"] = target
        s.bin += d; s.j["bufferViews"].append(bv)
        e = {"bufferView": len(s.j["bufferViews"]) - 1, "componentType": ctype, "count": len(a) if a.ndim > 1 else a.size, "type": kind}
        if mm: e["min"] = [float(v) for v in a.min(0)]; e["max"] = [float(v) for v in a.max(0)]
        s.j["accessors"].append(e); return len(s.j["accessors"]) - 1
    def sparse(s, a, mm=False):
        """Verplaatsingen zijn grotendeels nul: enkel de andere punten wegschrijven."""
        hit = np.nonzero(np.abs(a).max(1) > 1e-6)[0]
        if len(hit) > 0.6 * len(a) or not len(hit): return s.acc(a, 5126, "VEC3", 34962, mm)
        views = []
        for d in (hit.astype(np.uint32), a[hit]):
            while len(s.bin) % 4: s.bin.append(0)
            b = d.tobytes(); s.j["bufferViews"].append({"buffer": 0, "byteOffset": len(s.bin), "byteLength": len(b)}); s.bin += b; views.append(len(s.j["bufferViews"]) - 1)
        e = {"componentType": 5126, "count": len(a), "type": "VEC3", "sparse": {"count": len(hit), "indices": {"bufferView": views[0], "componentType": 5125}, "values": {"bufferView": views[1]}}}
        if mm: e["min"] = [float(v) for v in a.min(0)]; e["max"] = [float(v) for v in a.max(0)]
        s.j["accessors"].append(e); return len(s.j["accessors"]) - 1
    def material(s, name):
        for i, m in enumerate(s.j["materials"]):
            if m["name"] == name: return i
        s.j["materials"].append({"name": name, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.6}, "doubleSided": False}); return len(s.j["materials"]) - 1
    def node(s, name, surfaces, parent=None, pos=(0, 0, 0)):
        nd = {"name": name, "translation": [float(v) for v in pos]}
        if surfaces:
            keys = sorted({k for p, _ in surfaces for k in p.keys}); prims = []
            for p, mat in surfaces:
                idx = p.t.astype(np.uint32).ravel()
                at = {"POSITION": s.acc(p.v, 5126, "VEC3", 34962, True), "NORMAL": s.acc(p.n.astype(np.float32), 5126, "VEC3", 34962), "TEXCOORD_0": s.acc(p.uv, 5126, "VEC2", 34962),
                      "TEXCOORD_1": s.acc(p.uv2, 5126, "VEC2", 34962), "COLOR_0": s.acc(np.c_[srgb(p.col[:, :3]), np.clip(p.col[:, 3:], 0, 1)].astype(np.float32), 5126, "VEC4", 34962)}
                if p.tan is not None: at["TANGENT"] = s.acc(p.tan.astype(np.float32), 5126, "VEC4", 34962)
                pr = {"attributes": at, "indices": s.acc(idx, 5125, "SCALAR", 34963), "material": s.material(mat)}
                if keys:
                    pr["targets"] = []; base = vertex_normals(p.v, p.t)
                    for k in keys:
                        d = p.keys.get(k, np.zeros_like(p.v)).astype(np.float32); dn = vertex_normals(p.v + d, p.t) - base
                        dn[np.abs(d).max(1) + np.abs(dn).max(1) < 1e-6] = 0
                        pr["targets"].append({"POSITION": s.sparse(d, True), "NORMAL": s.sparse(dn.astype(np.float32))})
                prims.append(pr)
            me = {"name": name, "primitives": prims}
            if keys: me["extras"] = {"targetNames": keys}; me["weights"] = [0.0] * len(keys)
            s.j["meshes"].append(me); nd["mesh"] = len(s.j["meshes"]) - 1
        s.j["nodes"].append(nd); i = len(s.j["nodes"]) - 1
        if parent is None: s.j["scenes"][0]["nodes"].append(i)
        else: s.j["nodes"][parent].setdefault("children", []).append(i)
        return i
    def save(s, path):
        while len(s.bin) % 4: s.bin.append(0)
        s.j["buffers"] = [{"byteLength": len(s.bin)}]
        js = json.dumps(s.j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(s.bin)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(s.bin), b"BIN\0") + bytes(s.bin))
