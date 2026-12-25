"""Sounds of the Ardennes, synthesised like ../roubaix_tour/make_sounds.py (no recordings).
Run: python make_sounds.py   (needs numpy). wind and waterfall are seamless loops."""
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


def bark():
    x = np.zeros(int(RATE * 1.5))
    for at in (.0, .30, .85):
        t = T(.19); f = 520 - 230 * (t / .19) + 90 * np.sin(np.pi * t / .19)
        phase = 2 * np.pi * np.cumsum(f) / RATE
        tone = sum(np.sin(phase * k) / k for k in (1, 2, 3, 4, 5)) + rng.normal(0, .55, t.size)
        add(x, at, np.tanh(tone * 1.6) * np.clip(t / .012, 0, 1) * np.exp(-t * 15))
    save("bark.wav", x, .75)


def truck():
    t = T(1.9); on = ((t < .55) | ((t > .72) & (t < 1.75))).astype(float)
    on = np.convolve(on, np.hanning(600) / np.hanning(600).sum(), "same")
    save("truck.wav", np.tanh(sum(np.sin(2 * np.pi * f * t * k) / k for f in (185, 233, 277) for k in (1, 2, 3, 4, 5)) * .7) * on, .7)


wind(); waterfall(); racer(); boars(); bark(); truck()
