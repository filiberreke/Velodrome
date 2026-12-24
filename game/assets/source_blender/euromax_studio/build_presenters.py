"""Splitst de bestaande cartoonpresentatoren op voor de studioshots van EuroMax.

    python build_presenters.py        (pip install bpy numpy scipy)

De figuren komen rechtstreeks uit commentators/build_left_seated.py en build_right_seated.py; vorm en kleur zijn gelijk.
Nieuw is enkel de opdeling (lijf, hoofd, ogen, oogleden, wenkbrauwen, mond) met vormen om te knipperen, te kijken en te praten.
Uitvoer: game/euromax/presenters/presenter_links.glb en presenter_rechts.glb, in de coördinaten van de cabine.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np, bpy
from scipy.interpolate import LinearNDInterpolator, NearestNDInterpolator
from mesh_tools import *

HERE = Path(__file__).resolve(); OUT = HERE.parents[3] / "euromax/presenters"; SOURCES = HERE.parent.parent / "commentators"
NECK = np.array([0.0, 0.2025, 1.42])      # draaipunt van het hoofd (Blender)
HIDDEN = ("Trouser", "Rounded shoe", "Hip")                       # altijd achter het bureau
BODY = ("Simple white shirt", "Sleeve", "Simple mitten", "Thumb", "Short neck", "Folded", "Small shirt", "Blue lanyard", "Press pass", "Red pass", "Printed", "Twin collar",
        "Green", "White cuff", "Chest", "Oval chest", "Badge", "Lower jersey")
THIN = {"Full close shaven scalp": 0.45, "Black spectacle rim": 0.35, "Upper eyelid": 0.30, "Lower eyelid": 0.30, "Soft lower lip": 0.40, "Rounded shoe": 1}   # onnodig fijn verdeeld
godot = lambda a: np.stack([a[..., 0], a[..., 2], -a[..., 1]], -1).astype(np.float32)

def load(which):
    """Voert het bestaande bouwscript uit tot net voor het samenvoegen."""
    path = SOURCES / f"build_{which}_seated.py"; src = path.read_text(); src = src[:src.index("static=[o for")]
    import tempfile
    fake = Path(tempfile.mkdtemp()) / "a/b/c/x.py"; space = {"__file__": str(fake), "__name__": "bron"}
    exec(compile(src, str(path), "exec"), space); return [o for o in bpy.context.scene.objects if o.type == "MESH"]

def part(o, pivot):
    base = o.name.split(".")[0]
    if base in THIN and not o.data.shape_keys:
        m = o.modifiers.new("dun", "DECIMATE"); m.ratio = THIN[base]
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    else: me = o.data
    me.calc_loop_triangles(); L = np.array([l.vertex_index for l in me.loops]); T = np.array([t.loops[:] for t in me.loop_triangles])
    M = np.array(o.matrix_world); co = np.array([v.co[:] for v in me.vertices]); co = co @ M[:3, :3].T + M[:3, 3]
    N = np.array([n.vector[:] for n in me.corner_normals]) @ np.linalg.inv(M[:3, :3]); N /= np.maximum(np.linalg.norm(N, axis=1), 1e-9)[:, None]
    key = np.c_[L, np.round(N * 200)]; _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel()
    p = me.materials[0].node_tree.nodes["Principled BSDF"]; c = np.array(p.inputs["Base Color"].default_value[:3])
    q = Part(godot(co[L[first]] - pivot), inv[T], godot(N[first]), col=np.tile(np.r_[c, 1].astype(np.float32), (len(first), 1))); q.src = L[first]; return q

def grid(o):
    return np.array([(o.matrix_world @ v.co)[:] for v in o.data.vertices])

def build(which, who):
    objs = load(which); name = lambda o: o.name.split(".")[0]; pick = lambda s: [o for o in objs if name(o) == s]
    zero = np.zeros(3); used = set()
    def take(names, pivot):
        r = [o for o in objs if name(o).startswith(names)]; used.update(o.name for o in r); return [part(o, pivot) for o in r]
    used.update(o.name for o in objs if name(o).startswith(HIDDEN)); body = merge(take(BODY, zero))
    # --- mond: bestaande vorm 'open', plus een ronde stand
    m = [o for o in objs if o.data.shape_keys][0]; used.add(m.name); kb = m.data.shape_keys.key_blocks; W = np.array(m.matrix_world)
    rest, opened = (np.array([v.co[:] for v in k.data]) @ W[:3, :3].T + W[:3, 3] for k in (kb[0], kb[1]))
    mouth = part(m, NECK); mouth.v = godot(rest - NECK)[mouth.src]; n = len(rest) // 2
    rnd = rest.copy()
    for r in (slice(0, n), slice(n, None)): rnd[r, 0] = rest[r, 0] * 0.58; rnd[r, 1] = np.interp(rnd[r, 0], rest[r, 0], rest[r, 1])
    F = [q for i in range(n - 1) for q in ((i, i + 1, n + 1 + i), (i, n + 1 + i, n + i))]; mouth = Part(godot(rest - NECK), np.array(F), np.tile(np.float32([0, 0, 1]), (len(rest), 1)), col=np.tile(mouth.col[0], (len(rest), 1)))
    if np.cross(mouth.v[F[40][1]] - mouth.v[F[40][0]], mouth.v[F[40][2]] - mouth.v[F[40][0]])[2] < 0: mouth.t = mouth.t[:, ::-1]
    mouth.keys = {"open": godot(opened - rest), "round": godot(rnd - rest)}
    lip = take(("Soft lower lip",), NECK)[0]; X = lip.v[:, 0]; low = opened[n:] - rest[n:]
    lip.keys = {"open": np.stack([0 * X] + [np.interp(X, rest[n:, 0], godot(low)[:, k]) for k in (1, 2)], 1).astype(np.float32),
                "round": np.stack([-0.42 * X, 0 * X, np.interp(X * 0.58, rest[n:, 0], -rest[n:, 1]) - np.interp(X, rest[n:, 0], -rest[n:, 1])], 1).astype(np.float32)}
    # --- ogen
    whites = pick("Almond eye white"); lids, eyes = [], take(("Almond eye white",), NECK); lines = []; skin = pick("Mii inspired head")[0].data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value[:3]
    for w in whites:
        g = grid(w).reshape(9, 33, 3); side = np.sign(g[..., 0].mean()); f = godot(g - NECK)
        near = LinearNDInterpolator(f.reshape(-1, 3)[:, :2], f.reshape(-1, 3)[:, 2]); far = NearestNDInterpolator(f.reshape(-1, 3)[:, :2], f.reshape(-1, 3)[:, 2])
        depth = lambda x, y: np.where(np.isnan(near(x, y)), far(x, y), near(x, y))
        for q in take(("Hazel iris", "Dark pupil", "Eye highlight"), NECK):
            if np.sign(q.v[:, 0].mean()) != side: continue
            for k, dx in (("look_r", 0.010), ("look_l", -0.010)): q.keys[k] = np.stack([np.full(len(q.v), dx), 0 * q.v[:, 0], depth(q.v[:, 0] + dx, q.v[:, 1]) - depth(q.v[:, 0], q.v[:, 1])], 1).astype(np.float32)
            eyes.append(q)
        # ooglid: huidkleurig vlak dat vanaf de bovenrand over het oog zakt
        full = f + np.float32([0, 0, 0.0125]); shut = full.copy(); top = np.repeat(full[8:9], 9, 0); top[..., 2] = full[8, :, 2] - 0.010; v0 = top.reshape(-1, 3)
        T = np.array([q for r in range(8) for j in range(32) for q in ((r * 33 + j, r * 33 + j + 1, r * 33 + j + 34), (r * 33 + j, r * 33 + j + 34, r * 33 + j + 33))]); V1 = shut.reshape(-1, 3)
        if vertex_normals(V1, T)[150][2] < 0: T = T[:, ::-1]
        lids.append(Part(v0, T, vertex_normals(V1, T), col=np.tile(np.r_[skin, 1].astype(np.float32), (len(v0), 1)), keys={"blink": V1 - v0}))
        for q in take(("Upper eyelid",), NECK):      # het lijntje boven het oog zakt mee en wordt de wimperlijn
            if np.sign(q.v[:, 0].mean()) != side: continue
            order = np.argsort(f[8, :, 0]); hx = f[8, order, 0]; d = (f[0] + np.float32([0, 0, 0.0125]) - f[8])[order]
            q.keys = {"blink": np.stack([0 * q.v[:, 0], np.interp(q.v[:, 0], hx, d[:, 1]), np.interp(q.v[:, 0], hx, d[:, 2])], 1).astype(np.float32)}; lines.append(q)
    brows = merge(take(("Expressive brown eyebrow",), NECK)); brows.keys = {"brow": np.tile(np.float32([0, 0.015, -0.005]), (len(brows.v), 1))}
    head = merge([part(o, NECK) for o in objs if o.name not in used])
    g = Glb(); root = g.node("Presenter_" + who.capitalize(), None); M = "cartoon"
    g.node("Body", [(body, M)], root); piv = g.node("HeadPivot", None, root, godot(NECK)); parts = dict(Head=head, Eyes=merge(eyes), Lids=merge(lids + lines), Brows=brows, Mouth=merge([mouth, lip]))
    for k, p in parts.items(): g.node(k, [(p, M)], piv)
    OUT.mkdir(parents=True, exist_ok=True); f = OUT / f"presenter_{who}.glb"; g.save(f); parts["Body"] = body
    print(who, sum(len(p.t) for p in parts.values()), {k: len(p.t) for k, p in parts.items()}, f.stat().st_size // 1024, "kB")

if __name__ == "__main__":
    for a, b in (("left", "links"), ("right", "rechts")): build(a, b)
