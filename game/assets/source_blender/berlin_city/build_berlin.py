"""Models for the evening round of Berlin, computed point by point (no Blender): the lion that got
out, a bear with two jobs, ponies, zebras, ducks, penguins, monkeys, elephants, flamingos, the chariot on the Brandenburger Tor, the golden lady of the
Siegessäule, a doughnut nobody here calls a doughnut, and a small car with a two-stroke cough.

python3 build_berlin.py [name ...]     (needs numpy and Pillow)

Uses the mesh tools of ../roubaix_tour and ../ardennes. Metres, y up, front towards +z, +x is
the left side. Meshes with a name of their own (Leg, Head, Tail) have their hinge in the origin.
"""
from pathlib import Path
import math, sys
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'ardennes')); sys.path.insert(0, str(HERE.parent / 'roubaix_tour'))
import build_ardennes as kit
import build_landmarks as base
from build_ardennes import skin, ball, shade
from build_landmarks import Mesh, rgb, v, TAU, UP
base.OUT = HERE.parents[1] / 'berlin_city'
rng = np.random.default_rng(1844)


def lion():
    """Leo, 1.12 m at the shoulder. Not dangerous: he has just had his supper, or is about to."""
    sand, back, belly, mane, deep, black = rgb('#d6b07a'), rgb('#c29a64'), rgb('#efdcb6'), rgb('#94643c'), rgb('#74482a'), rgb('#17110d')
    def hide(t, a):
        up = math.sin(a * TAU); k = min(1, max(0, (up + .1) / 1.0)); low = min(1, max(0, (-up - .4) / .4))
        return shade(tuple((q + (b - q) * k) * (1 - low) + w * low for q, b, w in zip(sand, back, belly)), .98 + .02 * math.sin(t * 53 + a * 29))
    m = Mesh()
    skin(m, [(v(0, .86, -.86), .07, .09), (v(0, .86, -.78), .185, .22), (v(0, .87, -.46), .215, .265), (v(0, .85, -.05), .20, .24), (v(0, .87, .32), .235, .30), (v(0, .92, .56), .225, .30), (v(0, 1.00, .74), .15, .22)], hide, 18, 5)
    for s in (-1, 1): ball(m, v(s * .13, .80, -.56), (.12, .25, .22), sand, 10, 7); ball(m, v(s * .15, .84, .42), (.115, .26, .19), sand, 10, 7)
    head = Mesh()  # hinge at the neck: (0, 1.02, .66)
    # The mane: tufts in rings around the face, longest underneath.
    for ring, (z, r0, r1, n) in enumerate(((-.06, .10, .47, 22), (.05, .10, .45, 24), (.15, .09, .39, 24), (.235, .08, .31, 22))):
        for k in range(n):
            # A lock: thick in the middle, combed backwards by the run.
            t = TAU * (k + (ring % 2) * .5) / n; long = r1 * (.94 + .20 * max(0, -math.sin(t)) + .05 * math.sin(k * 5.1))
            o = lambda r, dz: v(math.cos(t) * r, .13 + math.sin(t) * r, z + dz)
            tone = shade(mane if (k + ring) % 3 else deep, .92 + .16 * rng.random()); wide = TAU / n * r1 * .52
            skin(head, [(o(r0, .07), wide * .7, .040), (o(r1 * .55, .055), wide * 1.05, .055), (o(r1 * .86, -.02), wide * .80, .042), (o(long, -.12), .012, .010)], lambda u, a, tone=tone: shade(tone, 1.08 - .22 * u), 6, 2)
    ball(head, v(0, .13, -.02), (.30, .31, .20), deep, 14, 8)
    skin(head, [(v(0, .15, .16), .17, .18), (v(0, .16, .26), .175, .175), (v(0, .13, .36), .125, .125), (v(0, .095, .47), .092, .085), (v(0, .085, .535), .075, .062), (v(0, .085, .555), .03, .03)], lambda t, a: belly if t > .62 and math.sin(a * TAU) < .5 else sand, 16, 5)
    ball(head, v(0, .128, .548), (.040, .026, .022), black, 9, 5)
    skin(head, [(v(0, .015, .33), .075, .030), (v(0, .000, .44), .066, .030), (v(0, .010, .515), .040, .022)], belly, 10, 3)
    head.quad(v(-.055, .034, .40), v(.055, .034, .40), v(.045, .036, .515), v(-.045, .036, .515), v(0, 1, 0), rgb('#8e2c2c'))
    for s in (-1, 1):
        ball(head, v(s * .078, .214, .384), (.040, .038, .020), belly, 12, 7); ball(head, v(s * .075, .212, .396), (.027, .029, .016), black, 10, 6); ball(head, v(s * .069, .223, .411), .008, rgb('#fff6da'), 5, 3)
        head.quad(v(s * .034, .252, .398), v(s * .122, .266, .366), v(s * .120, .250, .374), v(s * .036, .236, .408), v(0, .2, 1), deep)
        ball(head, v(s * .165, .325, .17), (.062, .068, .030), back, 9, 6); ball(head, v(s * .163, .320, .192), (.038, .044, .016), belly, 8, 5)
        for k in range(3): head.bar(v(s * .055, .075 + k * .014, .515), v(s * .21, .085 + k * .034, .47), .005, rgb('#f4ecd8'), 3)
    leg = Mesh()
    skin(leg, [(v(0, .10, 0), .098, .14), (v(0, -.14, .015), .080, .105), (v(0, -.36, -.015), .058, .066), (v(0, -.60, .0), .052, .056), (v(0, -.72, .015), .062, .070)], lambda t, a: sand if t < .8 else belly, 11, 3)
    skin(leg, [(v(0, -.755, -.05), .058, .045), (v(0, -.755, .05), .082, .052), (v(0, -.765, .13), .064, .038)], sand, 10, 3)
    tail = Mesh()
    skin(tail, [(v(0, 0, 0), .034, .034), (v(0, -.05, -.22), .027, .027), (v(0, -.24, -.42), .022, .022), (v(0, -.40, -.60), .020, .020), (v(0, -.38, -.78), .018, .018)], sand, 8, 4)
    skin(tail, [(v(0, -.385, -.74), .02, .02), (v(0, -.375, -.84), .060, .060), (v(0, -.36, -.95), .045, .045), (v(0, -.35, -1.03), .006, .006)], mane, 8, 3)
    base.write('lion.glb', dict(Paint=m, Head=head, Leg=leg, Tail=tail))


def bear():
    """A brown bear, 1.25 m at the shoulder and a good 2.4 m when he stands up. He does both, so he
    comes in pieces: Body with its hinge at the hips (spine along +z, so upright = turned a quarter),
    Head, Jaw, Arm + Paw (shoulder and elbow), Leg, and Snack: what he was eating."""
    fur, back, belly, tan, black, claw = rgb('#94775b'), rgb('#735a44'), rgb('#ab8e6c'), rgb('#e2cba6'), rgb('#15100d'), rgb('#2a211b')
    def tufts(t, a, tone): return shade(tone, .97 + .035 * math.sin(t * 71 + a * 37) * math.sin(a * 53 + t * 11))
    def hide(t, a):
        up = math.sin(a * TAU); k = min(1, max(0, (up + .15) / .95)); low = min(1, max(0, (-up - .35) / .4))  # one flows into the other
        return tufts(t, a, tuple((f + (b - f) * k) * (1 - low) + w * low for f, b, w in zip(fur, back, belly)))
    body = Mesh()
    skin(body, [(v(0, .04, -.44), .10, .12), (v(0, .02, -.36), .29, .30), (v(0, -.01, -.08), .43, .44), (v(0, -.04, .36), .455, .48), (v(0, .02, .78), .41, .45), (v(0, .10, 1.06), .31, .36), (v(0, .16, 1.26), .225, .26)], hide, 24, 6)
    ball(body, v(0, .33, .86), (.25, .17, .30), lambda *_: back, 14, 8)  # the hump between the shoulders
    for s in (-1, 1):
        ball(body, v(s * .27, -.10, -.02), (.19, .34, .31), lambda i, j: tufts(i * .13, j * .09, fur), 14, 9)
        ball(body, v(s * .29, -.02, .90), (.17, .27, .23), lambda i, j: tufts(i * .13, j * .09, fur), 14, 9)
    ball(body, v(0, .16, -.46), (.085, .085, .075), back, 9, 6)
    head = Mesh()  # hinge at the neck: (0, .16, 1.20) of the body
    def face(t, a): return tan if t > .66 else tufts(t, a, fur if math.sin(a * TAU) < .72 else back)
    skin(head, [(v(0, .02, -.10), .19, .20), (v(0, .08, .06), .25, .245), (v(0, .10, .20), .255, .235), (v(0, .05, .33), .185, .170), (v(0, .005, .44), .125, .108), (v(0, -.015, .56), .100, .082), (v(0, -.015, .605), .055, .05)], face, 20, 6)
    for s in (-1, 1): ball(head, v(s * .135, -.02, .16), (.125, .135, .13), lambda i, j: tufts(i * .13, j * .09, fur), 12, 8)  # cheeks
    ball(head, v(0, .042, .592), (.056, .040, .036), black, 12, 7)
    head.bar(v(0, .005, .628), v(0, -.050, .618), .010, black, 4)
    for s in (-1, 1):
        ball(head, v(s * .110, .182, .322), (.062, .062, .034), tan, 14, 8); ball(head, v(s * .108, .180, .342), (.040, .044, .026), black, 12, 8); ball(head, v(s * .098, .198, .366), .012, rgb('#fff6da'), 6, 4)
        head.quad(v(s * .050, .252, .350), v(s * .176, .266, .296), v(s * .174, .244, .310), v(s * .052, .230, .364), v(0, .2, 1), shade(back, .6))
        ball(head, v(s * .185, .285, .075), (.082, .085, .038), back, 12, 8); ball(head, v(s * .183, .280, .102), (.052, .055, .018), tan, 10, 6)
    jaw = Mesh()  # hinge at (0, -.075, .28) of the head
    skin(jaw, [(v(0, .010, .0), .105, .045), (v(0, -.012, .12), .088, .040), (v(0, -.012, .235), .062, .030), (v(0, -.004, .285), .022, .014)], shade(tan, .86), 12, 4)
    jaw.quad(v(-.060, .032, .06), v(.060, .032, .06), v(.045, .024, .23), v(-.045, .024, .23), v(0, 1, 0), rgb('#8e2c2c'))
    def claws(m, y, z, wide, tone=claw):
        for k in range(5): x = (k - 2) * wide; m.bar(v(x, y + .012, z - abs(k - 2) * .012), v(x, y - .022, z + .070 - abs(k - 2) * .014), .015, tone, 5)
    arm = Mesh()  # hinge at the shoulder: (+-.29, -.02, .92) of the body; the elbow is .46 below
    skin(arm, [(v(0, .06, 0), .145, .185), (v(0, -.14, .0), .135, .165), (v(0, -.33, -.015), .112, .125), (v(0, -.48, -.015), .098, .108)], lambda t, a: tufts(t, a, fur), 14, 4)
    paw = Mesh()
    skin(paw, [(v(0, .05, -.015), .098, .106), (v(0, -.12, .0), .094, .100), (v(0, -.30, .0), .096, .098), (v(0, -.40, .02), .108, .110)], lambda t, a: tufts(t, a, shade(fur, .92)), 14, 4)
    ball(paw, v(0, -.435, .055), (.122, .068, .150), lambda i, j: shade(back, .95), 14, 8); claws(paw, -.445, .175, .046)
    ball(paw, v(0, -.482, .03), (.075, .028, .070), black, 10, 5)
    for k in range(4): ball(paw, v((k - 1.5) * .050, -.482, .135 - abs(k - 1.5) * .012), (.021, .020, .024), black, 7, 4)
    leg = Mesh()  # hinge at the hip: (+-.25, -.06, 0); the sole is .86 below
    skin(leg, [(v(0, .10, 0), .165, .225), (v(0, -.18, .012), .155, .190), (v(0, -.44, .0), .122, .135), (v(0, -.68, -.008), .112, .118), (v(0, -.80, -.008), .118, .130)], lambda t, a: tufts(t, a, shade(fur, .95)), 14, 4)
    skin(leg, [(v(0, -.795, -.13), .080, .058), (v(0, -.795, .02), .120, .070), (v(0, -.805, .16), .128, .060), (v(0, -.815, .235), .090, .040)], shade(back, .95), 14, 4); claws(leg, -.815, .235, .046)
    snack = Mesh()  # in his paw: half a loaf with everything on it, one bite gone
    bun, crust = rgb('#d9a050'), rgb('#b8742c')
    for y, up in ((.050, 1), (-.050, -1)): skin(snack, [(v(-.24, y * .7, 0), .02, .01), (v(-.20, y, 0), .085, .040), (v(0, y * 1.1, 0), .100, .055), (v(.17, y, 0), .090, .042), (v(.20, y * .8, 0), .03, .012)], lambda t, a, up=up: crust if math.sin(a * TAU) * up > .1 else bun, 12, 4)
    for k in range(9): x = -.18 + k * .042; ball(snack, v(x, .012 * math.sin(k * 2.3), .070 + .012 * math.sin(k * 3.1)), (.030, .026, .040), rgb(('#5fa23a', '#c8392b', '#7a4326')[k % 3]), 7, 4); ball(snack, v(x, .012 * math.sin(k * 1.7), -.070), (.030, .026, .040), rgb(('#7a4326', '#5fa23a', '#e8d7a8')[k % 3]), 7, 4)
    base.write('bear.glb', dict(Body=body, Head=head, Jaw=jaw, Arm=arm, Paw=paw, Leg=leg, Snack=snack))


def elephant(name, grey):
    dark, light = shade(grey, .82), shade(grey, 1.12); ivory = rgb('#f0e7cf') if name == 'elephant.glb' else shade(grey, 1.15)
    def hide(t, a): return shade(grey, .93 + .09 * math.sin(t * 47 + a * 61) * math.sin(a * 23) + .05 * math.sin(a * TAU))
    m = Mesh()
    skin(m, [(v(0, 1.75, -1.42), .18, .30), (v(0, 1.78, -1.25), .60, .66), (v(0, 1.82, -.6), .80, .86), (v(0, 1.86, .15), .82, .90), (v(0, 1.95, .82), .70, .82), (v(0, 2.10, 1.18), .44, .58)], hide, 22, 6)
    skin(m, [(v(0, 2.20, 1.05), .44, .52), (v(0, 2.30, 1.42), .48, .56), (v(0, 2.22, 1.82), .36, .44), (v(0, 2.02, 2.06), .22, .26), (v(0, 1.60, 2.24), .160, .170), (v(0, 1.05, 2.30), .125, .13), (v(0, .60, 2.36), .100, .10), (v(0, .38, 2.52), .085, .085), (v(0, .42, 2.68), .070, .070)], hide, 18, 6)
    for s in (-1, 1):
        for x, z in ((.44, .78), (.46, -.92)): skin(m, [(v(s * x, 1.55, z), .27, .33), (v(s * x, .95, z), .23, .25), (v(s * x, .35, z), .205, .215), (v(s * x, .06, z + .02), .235, .25), (v(s * x, 0, z + .02), .23, .245)], lambda t, a: light if t > .93 else grey, 13, 4)
        rows = [[v(s * (.44 + .10 * math.sin(q) + .60 * r * math.sin(q)), 2.45 + .72 * r * math.cos(q) - .22 * r, 1.36 - .34 * r * math.sin(q) - .10 * math.sin(r * 5)) for r in (0, .4, .75, 1.0)] for q in np.linspace(-.25, 2.75, 11)]
        m.grid(rows, dark, lambda p: v(0, 0, 1)); m.grid(rows, grey, lambda p: v(0, 0, -1))
        ball(m, v(s * .36, 2.36, 1.74), .042, rgb('#120e0b'), 7, 5)
        skin(m, [(v(s * .20, 1.92, 1.94), .055, .055), (v(s * .29, 1.62, 2.20), .045, .045), (v(s * .30, 1.55, 2.50), .032, .032), (v(s * .24, 1.66, 2.74), .008, .008)], ivory, 9, 4)
    skin(m, [(v(0, 2.0, -1.42), .04, .04), (v(0, 1.5, -1.56), .028, .028), (v(0, .95, -1.52), .05, .05), (v(0, .80, -1.52), .01, .01)], dark, 7, 3)
    base.write(name, dict(Paint=m))


def flamingo():
    m = Mesh(); pink, rose, black = rgb('#f28aa2'), rgb('#dd5f80'), rgb('#1a1516')
    skin(m, [(v(0, 1.02, -.34), .01, .01), (v(0, 1.02, -.20), .07, .07), (v(0, 1.02, 0), .125, .14), (v(0, 1.06, .16), .08, .10), (v(0, 1.12, .22), .035, .04)], lambda t, a: rose if math.sin(a * TAU) > .3 and t < .6 else pink, 12, 4)
    skin(m, [(v(0, 1.10, .20), .036, .036), (v(0, 1.24, .32), .024, .024), (v(0, 1.46, .22), .021, .021), (v(0, 1.62, .24), .022, .022), (v(0, 1.66, .32), .034, .036), (v(0, 1.63, .39), .020, .024), (v(0, 1.55, .44), .008, .010)], lambda t, a: black if t > .93 else rgb('#f7d9d2') if t > .87 else pink, 9, 5)
    for x, z, k in ((.045, 0, 0), (-.045, .02, 1)):
        m.bar(v(x, .96, z), v(x, .55, z + .03), .024, rose, 5); m.bar(v(x, .55, z + .03), v(x, .02, z) if k == 0 else v(x, .62, z - .30), .020, rose, 5)
    m.quad(v(0, .01, -.03), v(.09, .01, -.03), v(.11, .01, .10), v(.0, .01, .10), UP, rose)
    base.write('flamingo.glb', dict(Paint=m))


def horse(m, o, tone, lift):
    P = lambda x, y, z: v(*o) + v(x, y, z)
    skin(m, [(P(0, 1.35, -.92), .10, .14), (P(0, 1.38, -.80), .27, .30), (P(0, 1.38, -.30), .29, .32), (P(0, 1.40, .30), .28, .34), (P(0, 1.48, .66), .22, .32), (P(0, 1.80, .92), .13, .24), (P(0, 2.16, 1.10), .10, .17), (P(0, 2.30, 1.22), .105, .13), (P(0, 2.16, 1.44), .075, .10), (P(0, 2.02, 1.60), .055, .065)], tone, 12, 4)
    for k in range(7): a = P(0, 1.78 + k * .085, .72 + k * .055); m.quad(a, a + v(0, .12, .05), a + v(0, .10, -.22), a + v(0, -.06, -.20), v(1, 0, 0), shade(tone(0, 0), .75)); m.quad(a, a + v(0, .12, .05), a + v(0, .10, -.22), a + v(0, -.06, -.20), v(-1, 0, 0), shade(tone(0, 0), .75))
    for x, z, up in ((.16, .52, lift), (-.16, .52, 0), (.17, -.70, 0), (-.17, -.70, 0)):
        knee = P(x, .78, z + (.42 if up else .02)); foot = P(x, .42 if up else .02, z + (.24 if up else -.02))
        skin(m, [(P(x, 1.30, z), .12, .16), (knee, .062, .075), (foot, .048, .055)], tone, 9, 3)
    skin(m, [(P(0, 1.52, -.90), .05, .05), (P(0, 1.35, -1.18), .08, .09), (P(0, .80, -1.24), .03, .04)], tone, 8, 3)


# --- the small zoo ---------------------------------------------------------------------------------------------

PONY_NECK, PONY_LEGS = v(0, .80, .44), [v(.15, .54, .33), v(-.15, .54, .33), v(.16, .55, -.42), v(-.16, .55, -.42)]  # Hinges; the same numbers are in berlin_city_zoo.gd.


def pony_body(m, coat, mane, o=v(0, 0, 0), tail=True):
    P = lambda x, y, z: o + v(x, y, z)
    skin(m, [(P(0, .72, -.72), .05, .07), (P(0, .74, -.65), .22, .24), (P(0, .73, -.37), .325, .325), (P(0, .68, -.02), .345, .335), (P(0, .71, .28), .305, .320), (P(0, .76, .48), .205, .250), (P(0, .79, .57), .08, .11)], coat, 14, 3)
    if tail:
        for k, (x, w) in enumerate(((0, .070), (.045, .055), (-.045, .055))): skin(m, [(P(x * .4, .89, -.68), .035, .035), (P(x, .82, -.86), w, w * .9), (P(x * 1.5, .46, -.92), w * 1.05, w), (P(x * 1.7, .12 + .05 * k, -.86), .012, .012)], lambda t, a, k=k: shade(mane, .92 + .08 * k), 6, 2)


def pony_neck(m, coat, mane, o=v(0, 0, 0), brush=False):
    """Neck and head, hinge in the origin. The fringe is so long that nobody has ever seen both eyes."""
    P = lambda x, y, z: o + v(x, y, z); dark = rgb('#1c1613')
    skin(m, [(P(0, -.12, -.16), .15, .20), (P(0, .04, .00), .150, .225), (P(0, .22, .12), .115, .185), (P(0, .38, .20), .095, .150), (P(0, .47, .29), .098, .125), (P(0, .43, .42), .098, .112), (P(0, .33, .56), .070, .082), (P(0, .26, .65), .064, .068), (P(0, .23, .70), .03, .04)], lambda t, a: shade(coat(t, a), .55) if t > .90 else coat(t, a), 12, 2)
    for s in (-1, 1):
        skin(m, [(P(s * .062, .56, .25), .034, .020), (P(s * .078, .65, .25), .030, .016), (P(s * .080, .72, .27), .004, .004)], coat, 7, 3)
        ball(m, P(s * .088, .45, .43), (.022, .030, .030), dark, 9, 6); ball(m, P(s * .098, .462, .445), .007, rgb('#fff6da'), 5, 3); ball(m, P(s * .034, .25, .69), .012, dark, 6, 4)
        if brush: continue
        for k in range(7):  # Locks down both sides of the neck.
            t = k / 6; y, z = .54 - .50 * t, .20 - .32 * t; long = .26 + .06 * math.sin(k * 2.1 + s)
            skin(m, [(P(s * .02, y + .07, z), .030, .045), (P(s * (.115 + .04 * t), y - .02, z + .01), .030, .052), (P(s * (.145 + .04 * t), y - long * .6, z + .03), .024, .044), (P(s * (.135 + .04 * t), y - long, z + .05), .005, .008)], lambda u, a, k=k: shade(mane, .88 + .07 * (k % 3)), 5, 1)
    if brush:
        for k in range(9): a = P(0, .60 - k * .066, .24 - k * .042); m.bar(a - v(0, .05, .02), a + v(0, .09, -.06), .055, mane if k % 2 else rgb('#f2efe6'))
        return
    for x, l in ((0, .25), (.045, .22), (-.045, .23), (.08, .17), (-.08, .18)): skin(m, [(P(x * .3, .60, .24), .028, .030), (P(x, .60, .36), .034, .030), (P(x * 1.3, .60 - l * .62, .50), .026, .020), (P(x * 1.4, .58 - l, .54), .004, .004)], lambda u, a, l=l: shade(mane, .9 + l * .5), 5, 2)


def pony_leg(m, coat, sock, o=v(0, 0, 0)):
    P = lambda x, y, z: o + v(x, y, z)
    skin(m, [(P(0, .08, 0), .08, .11), (P(0, -.06, .005), .100, .120), (P(0, -.24, .002), .064, .070), (P(0, -.39, -.002), .054, .058), (P(0, -.46, .004), .078, .082), (P(0, -.50, .008), .072, .078), (P(0, -.545, .012), .076, .084)], lambda t, a: rgb('#2b231d') if t > .90 else sock if t > .62 else coat(t, a), 8, 2)


def whole(coat, mane, sock, brush=False, legs=((0, 0), (0, 0), (0, 0), (0, 0))):
    m = Mesh(); pony_body(m, coat, mane); pony_neck(m, coat, mane, PONY_NECK, brush)
    for hinge in PONY_LEGS: pony_leg(m, coat, sock, hinge)
    return m


def pony():
    """A Shetlander: 1.0 m at the shoulder, most of it hair. Two coats in parts that move, and one whole for the roundabout."""
    fox, white, brown = rgb('#b06a38'), rgb('#efe9db'), rgb('#5a3c29')
    plain = lambda t, a: shade(fox, .95 + .10 * max(0, -math.sin(a * TAU)))
    patch = lambda t, a: brown if math.sin(t * 9 + 2.0 * math.sin(a * TAU) + 1.0) + .5 * math.sin(a * TAU * 2 + t * 5) > .15 else white
    parts = {}
    for name, coat, mane, sock in (('Fox', plain, rgb('#ecd6a4'), rgb('#efe3cc')), ('Patch', patch, rgb('#f3eee2'), white)):
        for part, make in (('Body', lambda m: pony_body(m, coat, mane)), ('Neck', lambda m: pony_neck(m, coat, mane)), ('Leg', lambda m: pony_leg(m, coat, sock))): m = Mesh(); make(m); parts[name + part] = m
    cream = rgb('#f4efe2'); parts['Whole'] = whole(lambda t, a: cream, rgb('#e0b84a'), rgb('#e0b84a'))
    base.write('pony.glb', parts)


def zebra():
    black, white = rgb('#1d1b1c'), rgb('#f1ede2')
    base.write('zebra.glb', dict(Paint=whole(lambda t, a: black if math.sin(t * 62 + 1.6 * math.sin(a * TAU)) > .12 else white, black, white, True)))


def duck():
    """A drake, a duck and a duckling; they float with the waterline in y = 0."""
    def bird(k, body, back, head, ring, bill):
        m = Mesh(); P = lambda x, y, z: v(x, y, z) * k
        skin(m, [(P(0, .16, -.34), .012, .010), (P(0, .10, -.24), .075, .050), (P(0, .05, -.08), .125, .095), (P(0, .05, .08), .120, .100), (P(0, .08, .18), .060, .070)], lambda t, a: back if math.sin(a * TAU) > .25 else body, 12, 3)
        skin(m, [(P(0, .08, .12), .060, .060), (P(0, .17, .16), .042, .045), (P(0, .22, .17), .040, .042)], lambda t, a: ring if .45 < t < .8 else head if t >= .8 else body, 9, 3)
        ball(m, P(0, .265, .185), (.056 * k, .054 * k, .064 * k), head, 11, 7); skin(m, [(P(0, .255, .235), .024 * k / k, .018), (P(0, .245, .30), .026, .010), (P(0, .243, .325), .012, .005)] if k == 1 else [(P(0, .255, .235), .018, .014), (P(0, .245, .30), .016, .007)], bill, 8, 2)
        for s in (-1, 1): ball(m, P(s * .047, .280, .212), .009 * k + .002, rgb('#120e0b'), 6, 4)
        return m
    yellow = rgb('#f4cf3e')
    base.write('duck.glb', dict(Drake=bird(1.0, rgb('#b9b6ae'), rgb('#8d877d'), rgb('#1f6b4a'), rgb('#f2f0e8'), rgb('#e3b52e')), Hen=bird(.94, rgb('#a5845c'), rgb('#7c5e3e'), rgb('#8a6b48'), rgb('#a5845c'), rgb('#cf8a33')), Chick=bird(.5, yellow, rgb('#d9ac2f'), yellow, yellow, rgb('#e07f28'))))


def penguin():
    m = Mesh(); coat, white, orange = rgb('#23272e'), rgb('#f4f2ea'), rgb('#f09a2c')
    skin(m, [(v(0, .02, 0), .09, .09), (v(0, .08, 0), .145, .135), (v(0, .26, 0), .165, .155), (v(0, .44, 0), .125, .120), (v(0, .54, 0), .080, .080)], lambda t, a: coat, 14, 3)
    skin(m, [(v(0, .05, .035), .07, .08), (v(0, .10, .040), .115, .112), (v(0, .26, .042), .130, .130), (v(0, .42, .035), .095, .098), (v(0, .50, .030), .05, .06)], white, 12, 3)
    ball(m, v(0, .605, .01), (.088, .090, .092), coat, 12, 8); skin(m, [(v(0, .60, .085), .022, .020), (v(0, .588, .165), .006, .006)], orange, 7, 2)
    for s in (-1, 1):
        ball(m, v(s * .052, .60, .045), (.040, .048, .048), white, 9, 6); ball(m, v(s * .060, .615, .085), .012, rgb('#120e0b'), 6, 4)
        skin(m, [(v(s * .12, .46, 0), .020, .050), (v(s * .215, .32, .01), .016, .050), (v(s * .245, .18, .02), .006, .015)], coat, 8, 3); ball(m, v(s * .06, .015, .06), (.045, .018, .075), orange, 8, 4)
    base.write('penguin.glb', dict(Paint=m))


def monkey():
    """Sits, and has seen everything."""
    m = Mesh(); fur, face, dark = rgb('#8a6a48'), rgb('#e0b48c'), rgb('#1a1412')
    skin(m, [(v(0, .0, -.02), .13, .12), (v(0, .07, -.02), .175, .165), (v(0, .24, -.01), .150, .140), (v(0, .40, .01), .100, .095)], lambda t, a: shade(fur, .95 + .12 * t), 13, 3); ball(m, v(0, .20, .085), (.10, .13, .07), shade(fur, 1.35), 10, 6)
    ball(m, v(0, .50, .03), (.118, .112, .112), fur, 13, 8); ball(m, v(0, .485, .092), (.082, .078, .062), face, 12, 7); ball(m, v(0, .452, .138), (.050, .036, .034), shade(face, 1.06), 10, 6)
    for s in (-1, 1):
        ball(m, v(s * .125, .505, .02), (.030, .042, .018), face, 8, 5); ball(m, v(s * .034, .505, .143), .013, dark, 7, 5)
        skin(m, [(v(s * .11, .36, .01), .042, .042), (v(s * .20, .22, .09), .034, .034), (v(s * .16, .12, .20), .028, .028), (v(s * .14, .10, .24), .030, .022)], fur, 8, 3)
        skin(m, [(v(s * .10, .05, .02), .070, .070), (v(s * .19, .16, .15), .050, .050), (v(s * .16, .04, .24), .034, .034), (v(s * .15, .025, .33), .034, .018)], fur, 8, 3)
    skin(m, [(v(0, .05, -.14), .024, .024), (v(.10, .03, -.30), .020, .020), (v(.26, .05, -.34), .018, .018), (v(.34, .14, -.28), .016, .016)], fur, 7, 4)
    base.write('monkey.glb', dict(Paint=m))


def woman(m, tone, wings=True, y=0.0, z=0.0, arm=1):
    """A lady in a long robe; proportions of a statue that is seen from far below."""
    P = lambda a, b, c: v(a, b + y, c + z)
    skin(m, [(P(0, 0, 0), .46, .40), (P(0, .10, 0), .44, .38), (P(0, .70, 0), .31, .27), (P(0, 1.12, 0), .21, .18), (P(0, 1.42, .02), .235, .19), (P(0, 1.62, 0), .13, .11), (P(0, 1.70, 0), .07, .07)], lambda t, a: shade(tone, .82 + .30 * (.5 + .5 * math.sin(a * TAU * 9 + t * 4))), 26, 5)
    ball(m, P(0, 1.86, .01), (.115, .145, .125), tone, 12, 8); ball(m, P(0, 1.92, -.05), (.13, .12, .13), shade(tone, .8), 10, 6)
    for s in (-1, 1):
        up = s == arm
        skin(m, [(P(s * .19, 1.52, 0), .075, .08), (P(s * .42, 1.62 if up else 1.36, .10), .058, .060), (P(s * .60, 2.02 if up else 1.42, .16 if up else .34), .040, .042)], tone, 9, 3)
        if wings:
            for k in range(9):
                t = k / 8; a, b = P(s * .10, 1.55 - t * .30, -.14), P(s * (.30 + .25 * t), 1.85 - .55 * t, -.30); tip = P(s * (1.30 - .70 * t * t), 2.55 - 1.9 * t, -.62 - .12 * t)
                for f in (1, -1): m.quad(a, b, tip, P(s * .10, 1.42 - t * .30, -.14) * .4 + tip * .6, v(0, .1, f), shade(tone, .95 - .04 * (k % 2) * 3))


def victoria():
    """8.3 m of gilded bronze in the real world; built at 2 m, scaled in the game."""
    m = Mesh(); gold = rgb('#f3c64a'); woman(m, gold)
    m.bar(v(.60, 1.98, .16), v(.60, 2.26, .16), .03, gold)
    for k in range(18): t0, t1 = TAU * k / 18, TAU * (k + 1) / 18; m.bar(v(.60 + .19 * math.cos(t0), 2.42 + .19 * math.sin(t0), .16), v(.60 + .19 * math.cos(t1), 2.42 + .19 * math.sin(t1), .16), .07, shade(gold, .9 if k % 2 else 1.05))
    m.bar(v(-.62, .10, .34), v(-.60, 2.70, .34), .045, gold); m.box((-.80, 2.66, .31), (-.40, 2.80, .37), gold)
    ball(m, v(0, -.30, 0), (.50, .34, .50), shade(gold, .85), 16, 8)
    base.write('victoria.glb', dict(Paint=m))


def quadriga():
    m = Mesh(); green = rgb('#6fae97'); tone = lambda t, a: shade(green, .84 + .2 * (.5 + .5 * math.sin(a * TAU)))
    for k, x in enumerate((-1.35, -.45, .45, 1.35)): horse(m, (x, 0, .75 - .10 * abs(x)), tone, k % 2)
    for s in (-1, 1):
        for k in range(12): t0, t1 = TAU * k / 12, TAU * (k + 1) / 12; m.bar(v(s * .72, .62 + .58 * math.cos(t0), -1.75 + .58 * math.sin(t0)), v(s * .72, .62 + .58 * math.cos(t1), -1.75 + .58 * math.sin(t1)), .09, green); m.bar(v(s * .72, .62, -1.75), v(s * .72, .62 + .56 * math.cos(t0), -1.75 + .56 * math.sin(t0)), .05, green)
    m.box((-.60, .62, -2.25), (.60, .78, -1.10), shade(green, .8)); m.box((-.60, .78, -1.20), (.60, 1.62, -1.08), green); [m.box((s * .60 - .05, .78, -2.1), (s * .60 + .05, 1.42, -1.1), green) for s in (-1, 1)]; m.bar(v(0, .8, -1.1), v(0, 1.1, .6), .08, green)
    woman(m, green, True, .74, -1.72)
    m.bar(v(.60, 1.0, -1.52), v(.60, 4.05, -1.52), .055, green)
    for k in range(16): t0, t1 = TAU * k / 16, TAU * (k + 1) / 16; m.bar(v(.60 + .30 * math.cos(t0), 3.92 + .30 * math.sin(t0), -1.52), v(.60 + .30 * math.cos(t1), 3.92 + .30 * math.sin(t1), -1.52), .08, green)
    m.box((-1.9, -.35, -2.6), (1.9, 0, 2.2), shade(green, .7))
    base.write('quadriga.glb', dict(Paint=m))


def pfannkuchen():
    """2.2 m across. With jam, and with sugar on top, as it should be."""
    m = Mesh(); crust, pale, sugar, jam = rgb('#b9712c'), rgb('#efd49b'), rgb('#fbf8f2'), rgb('#a5182b'); seeds = rng.random((900, 2)) * [1, TAU]
    rows, sides = 26, 44; prof = lambda i: (max(0, math.sin(math.pi * i / rows)) ** .72 * 1.1, .74 * math.cos(math.pi * i / rows) + .74)
    grid = [[v(prof(i)[0] * math.cos(TAU * j / sides), prof(i)[1], prof(i)[0] * math.sin(TAU * j / sides)) for j in range(sides + 1)] for i in range(rows + 1)]
    def paint(i, j):
        t = (i + .5) / rows
        if t < .30: return sugar if rng.random() < .82 - t * 1.5 else shade(crust, .95 + .1 * rng.random())
        if .45 < t < .58: return shade(pale, .94 + .1 * rng.random())
        return shade(crust, (.92 if t < .5 else .80) + .12 * rng.random())
    m.grid(grid, paint, lambda p: p - v(0, .74, 0))
    ball(m, v(0, .70, 1.05), (.17, .12, .10), jam, 12, 7); skin(m, [(v(.02, .66, 1.10), .06, .05), (v(.03, .48, 1.12), .045, .04), (v(.03, .34, 1.09), .055, .05), (v(.03, .28, 1.08), .01, .01)], jam, 8, 3)
    base.write('pfannkuchen.glb', dict(Paint=m))


def runabout():
    """The car of the race director for tonight: 26 horsepower, one of them asleep. No real make."""
    m, g, lit, w = Mesh(), Mesh(), Mesh(), Mesh(); sky, cream, chrome, black = rgb('#8fc0c4'), rgb('#efe6cf'), rgb('#cfd4d6'), rgb('#17181a')
    side = [(-1.72, .34), (-1.78, .62), (-1.70, .84), (-1.05, .90), (1.00, .88), (1.62, .80), (1.74, .60), (1.70, .34)]
    for s in (-1, 1):
        for (z0, y0), (z1, y1) in zip(side, side[1:]): m.quad(v(s * .74, .30, z0), v(s * .74, .30, z1), v(s * .74, y1, z1), v(s * .74, y0, z0), v(s, 0, 0), sky)
        m.quad(v(s * .75, .56, -1.70), v(s * .75, .56, 1.66), v(s * .75, .66, 1.66), v(s * .75, .66, -1.70), v(s, 0, 0), cream)
    for (z0, y0), (z1, y1) in zip(side, side[1:]): m.quad(v(-.74, y0, z0), v(.74, y0, z0), v(.74, y1, z1), v(-.74, y1, z1), v(0, .6, z0 + z1), sky)
    cabin = [(-1.18, .90), (-.98, 1.36), (.28, 1.38), (.82, .89)]
    for (z0, y0), (z1, y1) in zip(cabin, cabin[1:]):
        flat = abs(y1 - y0) < .1; m.quad(v(-.62, y0, z0), v(.62, y0, z0), v(.62, y1, z1), v(-.62, y1, z1), v(0, 1, .1 * (z0 + z1)), cream if flat else sky)
        if not flat: a, b = .12, .88; n = v(0, (z1 - z0), -(y1 - y0)) * (1 if z0 > 0 else -1); n = n / np.linalg.norm(n) * .012; n = n if n[1] > 0 else -n; g.quad(v(-.54, y0 + (y1 - y0) * a, z0 + (z1 - z0) * a) + n, v(.54, y0 + (y1 - y0) * a, z0 + (z1 - z0) * a) + n, v(.54, y0 + (y1 - y0) * b, z0 + (z1 - z0) * b) + n, v(-.54, y0 + (y1 - y0) * b, z0 + (z1 - z0) * b) + n, n, rgb('#20303a'))
    for s in (-1, 1):
        m.quad(v(s * .66, .88, -1.18), v(s * .66, .88, .82), v(s * .62, 1.38, .28), v(s * .62, 1.36, -.98), v(s, .1, 0), sky); g.quad(v(s * .668, .94, -1.02), v(s * .668, .94, -.30), v(s * .640, 1.30, -.30), v(s * .640, 1.30, -.88), v(s, .1, 0), rgb('#20303a')); g.quad(v(s * .668, .94, -.22), v(s * .668, .94, .64), v(s * .640, 1.30, .28), v(s * .640, 1.30, -.22), v(s, .1, 0), rgb('#20303a'))
        ball(m, v(s * .52, .66, 1.71), (.135, .135, .05), chrome, 14, 6); ball(lit, v(s * .52, .66, 1.745), (.105, .105, .035), rgb('#fff2c4'), 12, 6); lit.quad(v(s * .66, .58, -1.785), v(s * .50, .58, -1.785), v(s * .50, .74, -1.76), v(s * .66, .74, -1.76), v(0, 0, -1), rgb('#ff3a26'))
        m.quad(v(s * .755, .84, -.26), v(s * .755, .84, -.10), v(s * .755, .80, -.10), v(s * .755, .80, -.26), v(s, 0, 0), chrome)
    for z in (1.76, -1.80): m.box((-.70, .36, min(z, z * 1.03)), (.70, .46, max(z, z * 1.03)), chrome)
    for k in range(5): m.box((-.34, .54 + k * .05, 1.735), (.34, .565 + k * .05, 1.755), chrome)
    m.box((-.50, 1.40, .02), (.50, 1.46, .07), chrome); m.box((-.50, 1.40, .20), (.50, 1.46, .25), chrome)
    lit.box((-.56, 1.46, .04), (.56, 1.72, .22), rgb('#ffd23f')); m.bar(v(.40, .30, -1.75), v(.40, .28, -1.98), .05, black)
    m.box((-.62, .20, -1.6), (.62, .36, 1.6), black)
    ring = [(0, -.07), (.13, -.08), (.15, -.09), (.235, -.095), (.265, -.07), (.265, .07), (.235, .095), (.15, .09), (.13, .08), (0, .07)]
    w.grid([[v(y, r * math.cos(TAU * k / 16), r * math.sin(TAU * k / 16)) for r, y in ring] for k in range(17)], lambda i, j: black if 2 <= j <= 6 else chrome, lambda p: v(np.sign(p[0]) * .6 if abs(p[0]) > .06 else 0, p[1] * 3, p[2] * 3))
    base.write('runabout.glb', dict(Paint=m, Glass=g, Lit=lit, Wheel=w))


ALL = dict(lion=lion, bear=bear, elephant=lambda: elephant('elephant.glb', rgb('#8b8a88')), elephant_stone=lambda: elephant('elephant_stone.glb', rgb('#cbb98f')), flamingo=flamingo, pony=pony, zebra=zebra, duck=duck, penguin=penguin, monkey=monkey, victoria=victoria, quadriga=quadriga, pfannkuchen=pfannkuchen, runabout=runabout)
if __name__ == '__main__':
    for name in sys.argv[1:] or ALL: ALL[name]()
