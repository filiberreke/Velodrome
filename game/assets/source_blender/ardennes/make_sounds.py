"""Sounds of the Ardennes, synthesised like ../roubaix_tour/make_sounds.py (no recordings).
The bark is a real one: see make_bark.py.
Run: python make_sounds.py   (needs numpy). wind, waterfall and brook are seamless loops."""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
source = open(os.path.join(HERE, "../roubaix_tour/make_sounds.py"), encoding="utf-8").read()
tools = source[:source.index("\ndef cobbles(")].replace('"../../roubaix_tour"', '"../../ardennes"')
space = {"__file__": os.path.abspath(__file__), "__name__": "tools"}
exec(compile(tools, "make_sounds.py", "exec"), space)
save, band, add, RATE, rng = (space[k] for k in ("save", "band", "add", "RATE", "rng"))
T = lambda s: np.arange(int(s * RATE)) / RATE


def wind():
    n = RATE * 8; t = np.arange(n) / n * 2 * np.pi
    low, high = band(n, 90, 420), band(n, 500, 1300)
    gust = .55 + .28 * np.sin(t * 2 + 1) + .17 * np.sin(t * 5 + 2)
    save("wind.wav", low / low.std() * gust + high / high.std() * .28 * gust ** 3, .5)


def waterfall():
    n = RATE * 5; a, b = band(n, 120, 900), band(n, 900, 6000)
    save("waterfall.wav", a / a.std() + b / b.std() * .8, .5)


def racer():
    """Eight cylinders that come, pass and go: pitch drops by the Doppler effect."""
    t = T(7.0); near = 3.6; v = 24.0; x = (t - near) * v
    doppler = 1 / (1 + (v / 340) * x / np.hypot(x, 5.0))
    rev = 146 * (1 + .10 * np.sin(t * .9)) * doppler
    rev *= np.where((t % 1.9) < .09, .86, 1.0)
    phase = 2 * np.pi * np.cumsum(rev) / RATE
    tone = sum(np.sin(phase * k + k) / k ** .72 for k in (.5, 1, 1.5, 2, 3, 4, 5, 6, 8))
    tone = np.tanh(tone * 1.4) + rng.normal(0, .16, t.size) * (1 + np.sin(phase))
    save("racer.wav", tone / (1 + np.abs(x) / 9.0) * np.clip(t / .5, 0, 1) * np.clip((7 - t) / .8, 0, 1), .85)


def boars():
    """Grunts of the old ones, squeaks of the young."""
    x = np.zeros(int(RATE * 3.2))
    for at in (.05, .42, .78, 1.30, 1.62, 2.2):
        t = T(.26); f = rng.uniform(70, 105) * (1 - .3 * t / .26)
        pulse = np.sign(np.sin(2 * np.pi * np.cumsum(f) / RATE)) * .5 + rng.normal(0, .5, t.size)
        env = np.sin(np.pi * np.clip(t / .26, 0, 1)) ** .6
        k = np.convolve(pulse * env, np.hanning(22) / 11, "same"); add(x, at, k)
    for at in (.6, .95, 1.1, 1.8, 1.95, 2.35):
        t = T(.14); f = rng.uniform(720, 980) + 420 * np.sin(np.pi * t / .14)
        add(x, at, np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.sin(np.pi * t / .14) * .30)
    save("boars.wav", x, .7)


def truck():
    t = T(1.9); on = ((t < .55) | ((t > .72) & (t < 1.75))).astype(float)
    on = np.convolve(on, np.hanning(600) / np.hanning(600).sum(), "same")
    save("truck.wav", np.tanh(sum(np.sin(2 * np.pi * f * t * k) / k for f in (185, 233, 277) for k in (1, 2, 3, 4, 5)) * .7) * on, .7)


def brook():
    """A stream over stones: a soft rush, and bubbles that each sing one short rising note."""
    n = RATE * 9; x = band(n, 250, 1500); x = x / x.std() * .30
    t = np.arange(n) / n * 2 * np.pi; x *= .8 + .2 * np.sin(t * 7) * np.sin(t * 3 + 1)
    hiss = band(n, 1800, 5200); x += hiss / hiss.std() * .07
    for _ in range(520):
        long = rng.uniform(.018, .075); u = T(long); f = np.exp(rng.uniform(np.log(380), np.log(1750)))
        tone = np.sin(2 * np.pi * np.cumsum(f * (1 + rng.uniform(.05, .45) * u / long)) / RATE) * np.exp(-u / long * 3.2) * np.clip(u / .003, 0, 1)
        x[(rng.integers(n) + np.arange(u.size)) % n] += tone * rng.uniform(.12, .75) * (700 / f) ** .35
    save("brook.wav", x, .5)


def grid():
    """Two wheels over the seventeen tubes of a cattle grid at 36 km/h; the game plays it faster or slower."""
    x = np.zeros(int(RATE * 1.1)); gap = 2.72 / 16 / 10
    for wheel, late in enumerate((0.0, .1)):
        for k in range(17):
            u = T(.085); loud = rng.uniform(.75, 1.0) * (1 if wheel == 0 else .9); f = 168 * rng.uniform(.96, 1.04)
            knock = np.sin(2 * np.pi * f * u) * np.exp(-u / .016) + rng.normal(0, .5, u.size) * np.exp(-u / .0035)
            ring = sum(np.sin(2 * np.pi * g * (1 + .01 * k) * u) * np.exp(-u / d) * a for g, d, a in ((742, .030, .30), (1310, .020, .20), (2240, .012, .12)))
            add(x, .02 + late + k * gap + rng.normal(0, .0006), (knock + ring) * loud)
    u = T(.55); add(x, .30, sum(np.sin(2 * np.pi * g * u) * np.exp(-u / .13) * a for g, a in ((211, .30), (523, .12), (742, .10))) * np.clip(u / .01, 0, 1))
    save("grid.wav", np.tanh(x * 1.1), .8)


def bmx():
    """Off the wood, a freewheel that buzzes overhead, and two tyres on hard earth."""
    x = np.zeros(int(RATE * 2.3))
    for at, loud in ((.02, .8), (.07, .5)):
        u = T(.12); add(x, at, (np.sin(2 * np.pi * 120 * u) + rng.normal(0, .4, u.size)) * np.exp(-u / .025) * loud)
    u = T(1.55); near = np.exp(-((u - .78) / .42) ** 2); rate = 62 * (1.06 - .12 / (1 + np.exp(-(u - .78) * 7)))
    tick = np.diff(np.floor(np.cumsum(rate) / RATE), prepend=0) > 0; click = np.sin(2 * np.pi * 3100 * T(.006)) * np.exp(-T(.006) / .0014)
    add(x, .08, np.convolve(tick.astype(float), click)[:u.size] * (.25 + near) * .8)
    air = band(u.size, 300, 1800); add(x, .08, air / air.std() * .16 * near)
    for at, loud in ((1.62, 1.0), (1.69, .8)):
        u = T(.28); add(x, at, (np.sin(2 * np.pi * 74 * u) * 1.2 + rng.normal(0, .5, u.size) * np.exp(-u / .02)) * np.exp(-u / .055) * loud)
    u = T(.25); add(x, 1.66, np.sin(2 * np.pi * 2350 * u) * (np.sin(2 * np.pi * 38 * u) > .6) * np.exp(-u / .07) * .18)
    save("bmx.wav", x, .7)


wind(); waterfall(); racer(); boars(); truck(); brook(); grid(); bmx()
