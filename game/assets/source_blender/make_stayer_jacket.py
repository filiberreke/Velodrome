"""Red/black motorbike jacket for the stayer pacer, in the UV-v1 kit layout of
make_national_kits.py (torso + two sleeves), so stayer_visual.gd can wear it like a kit.

    python make_stayer_jacket.py [out.png]      (default: ../stayer/stayer_jacket.png)

Cell parameters: u 0..1 = one turn around the body/arm (cell width = 1.5 turns), back at
u=0, front at u=.5, the rider's left at u=.75 (torso); v 0 = waist/wrist, 1 = neck/shoulder.
"""
import math, os, sys
from PIL import Image, ImageDraw

SIZE = 1024
REGIONS = {"torso": (.02, .52, .60, .98), "sleeve_L": (.62, .52, .78, .98), "sleeve_R": (.80, .52, .96, .98)}
NAVY = (27, 31, 44)
NAVY_DARK = (17, 20, 29)
RED = (196, 28, 36)
WHITE = (236, 236, 232)
ZIP = (70, 72, 78)

def mix(a, b, t): return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))

def edge(d, w=0.004):
    """0..1 soft step for anti-aliasing a boundary at distance d (cell units)."""
    return max(0.0, min(1.0, 0.5 + d / w))

def torso(u, v):
    u %= 1.0
    front = math.cos((u - 0.5) * math.tau)        # 1 at the front, -1 at the back
    left = math.sin((u - 0.5) * math.tau)         # +1 rider's left
    # Red lower body with a diagonal top edge (low on the left hip, up towards the right
    # shoulder at the front), like the reference jacket; level across the back.
    top = 0.66 + 0.1 * (-left) * max(0.0, front) + 0.04 * max(0.0, -front)
    col = mix(NAVY, RED, edge(top - v))
    # white piping just above the red
    stripe = abs(v - (top + 0.018))
    col = mix(col, WHITE, edge(0.007 - stripe, 0.003))
    # hem band at the waist and a dark collar band
    if v < 0.5: col = mix(col, NAVY_DARK, edge(0.5 - v))
    if v > 0.94: col = mix(col, NAVY_DARK, edge(v - 0.94))
    # front zip, slightly to the rider's right like a storm flap
    zu = abs(((u - 0.5 + 0.5) % 1.0) - 0.5 + 0.012)
    col = mix(col, ZIP, edge(0.0035 - zu, 0.002) * (v > 0.48))
    return col

def sleeve(u, v, side):
    u %= 1.0
    outer = math.cos((u - (0.25 if side > 0 else 0.75)) * math.tau)   # 1 on the outside
    col = NAVY
    # red over the shoulder, sweeping down the outside of the upper arm
    col = mix(col, RED, edge((0.86 - 0.1 * (1 - outer)) - (1 - v)) * edge(v - 0.62))
    # broad white band on the upper arm (logo band, no lettering)
    col = mix(col, WHITE, edge(0.06 - abs(v - 0.55)) * 1.0)
    col = mix(col, RED, edge(0.006 - abs(v - 0.55)))
    # red forearm panel on the outer side, dark cuff
    col = mix(col, RED, edge(0.12 - abs(v - 0.27)) * edge(outer + 0.15, 0.1))
    if v < 0.07: col = mix(col, NAVY_DARK, edge(0.07 - v))
    return col

def main(out):
    im = Image.new("RGBA", (SIZE, SIZE), (*NAVY, 255))
    px = im.load()
    for name, (x0, y0, x1, y1) in REGIONS.items():
        X0, X1 = int(x0 * SIZE), int(x1 * SIZE)
        Y0, Y1 = int((1 - y1) * SIZE), int((1 - y0) * SIZE)
        for py in range(Y0, Y1):
            v = 1.0 - (py + 0.5 - Y0) / (Y1 - Y0)
            for px_ in range(X0, X1):
                u = (px_ + 0.5 - X0) / (X1 - X0) * 1.5
                if name == "torso": c = torso(u, v)
                else: c = sleeve(u, v, 1 if name == "sleeve_L" else -1)
                px[px_, py] = (*c, 255)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    im.save(out)
    print("wrote", out)

if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "stayer", "stayer_jacket.png"))
