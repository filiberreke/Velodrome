"""Distance model of the EuroMax box: same shape, one vertex-coloured mesh.

Reads  assets/broadcast/euromax_cycling_box.glb  (320k triangles, 32 materials)
Writes assets/broadcast/euromax_cycling_box_far.glb
Run from game/:  python3 assets/source_blender/broadcast/make_euromax_box_far.py
Needs: pip install numpy meshoptimizer
"""
import json
import struct

import meshoptimizer as mo
import numpy as np

SOURCE = "assets/broadcast/euromax_cycling_box.glb"
TARGET = "assets/broadcast/euromax_cycling_box_far.glb"
NODE = "EuroMaxCycling_Opaque"
ERROR_M = 0.015  # Under one pixel from 20 m at 1080p.
LOCK_NOTHING, ERROR_ABSOLUTE, PRUNE = 0, 4, 8
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

blob = open(SOURCE, "rb").read()
length = struct.unpack("<I", blob[12:16])[0]
gltf = json.loads(blob[20:20 + length])
binary = blob[28 + length:]


def read(index):
    a = gltf["accessors"][index]
    view = gltf["bufferViews"][a["bufferView"]]
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    n = a["count"] * WIDTH[a["type"]]
    return np.frombuffer(binary, TYPES[a["componentType"]], n, start).reshape(a["count"], -1)


node = next(n for n in gltf["nodes"] if n.get("name") == NODE)
points, normals, colours = [], [], []
before = 0
for part in gltf["meshes"][node["mesh"]]["primitives"]:
    position = read(part["attributes"]["POSITION"])
    index = read(part["indices"]).ravel().astype(np.uint32)
    before += len(index) // 3
    # Weld on position only: hard edges and UV seams block edge collapses.
    welded, remap = np.unique(np.round(position, 5), axis=0, return_inverse=True)
    welded = np.ascontiguousarray(welded.astype(np.float32))
    index = remap.ravel()[index].astype(np.uint32)
    out = np.zeros_like(index)
    count = mo.simplify(out, index, welded, len(index), len(welded), 12,
                        0, ERROR_M, ERROR_ABSOLUTE | PRUNE)
    tri = welded[out[:count]].reshape(-1, 3, 3)
    normal = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    size = np.linalg.norm(normal, axis=1)
    tri, normal = tri[size > 1e-8], (normal / np.maximum(size, 1e-12)[:, None])[size > 1e-8]
    material = gltf["materials"][part["material"]]
    paint = material.get("pbrMetallicRoughness", {}).get("baseColorFactor", [1, 1, 1, 1])
    points.append(tri.reshape(-1, 3))
    normals.append(np.repeat(normal, 3, axis=0))
    colours.append(np.tile(np.array(paint, np.float32), (len(tri) * 3, 1)))

points, normals, colours = (np.concatenate(x).astype(np.float32) for x in (points, normals, colours))
colours[:, 3] = 1.0
data = points.tobytes() + normals.tobytes() + colours.tobytes()
n = len(points)
scene = {
    "asset": {"version": "2.0", "generator": "make_euromax_box_far.py"},
    "scene": 0, "scenes": [{"nodes": [0]}],
    "nodes": [{"name": "EuroMaxCycling_Far", "mesh": 0, "translation": node.get("translation", [0, 0, 0])}],
    "materials": [{"name": "Far paint", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.7}}],
    "meshes": [{"name": "EuroMaxCycling_Far", "primitives": [
        {"attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2}, "material": 0}]}],
    "accessors": [
        {"bufferView": 0, "componentType": 5126, "count": n, "type": "VEC3",
         "min": points.min(0).tolist(), "max": points.max(0).tolist()},
        {"bufferView": 1, "componentType": 5126, "count": n, "type": "VEC3"},
        {"bufferView": 2, "componentType": 5126, "count": n, "type": "VEC4"}],
    "bufferViews": [
        {"buffer": 0, "byteOffset": 0, "byteLength": n * 12},
        {"buffer": 0, "byteOffset": n * 12, "byteLength": n * 12},
        {"buffer": 0, "byteOffset": n * 24, "byteLength": n * 16}],
    "buffers": [{"byteLength": len(data)}],
}
text = json.dumps(scene, separators=(",", ":")).encode()
text += b" " * (-len(text) % 4)
with open(TARGET, "wb") as out_file:
    out_file.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data)))
    out_file.write(struct.pack("<I4s", len(text), b"JSON") + text)
    out_file.write(struct.pack("<I4s", len(data), b"BIN\0") + data)
print(f"{before} -> {n // 3} triangles, {len(data) / 1e6:.2f} MB")
