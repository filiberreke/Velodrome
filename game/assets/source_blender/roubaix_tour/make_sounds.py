"""Ambient sound for the ride through Roubaix, synthesised from noise and tones (no recordings).
Run: python make_sounds.py   (needs numpy). Loops are seamless."""
import os
import wave
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../roubaix_tour")
RATE = 22050
rng = np.random.default_rng(1896)


def save(name, x, peak=.8):
    x = x / np.abs(x).max() * peak
    with wave.open(os.path.join(OUT, name), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def band(n, lo, hi, slope=1.0):
    """Looping noise between lo and hi Hz (made in the frequency domain, so it wraps)."""
    f = np.fft.rfftfreq(n, 1 / RATE)
    amp = np.exp(-(np.log(np.maximum(f, 1) / np.sqrt(lo * hi)) / np.log(np.sqrt(hi / lo)) * 1.2) ** 2) * slope
    return np.fft.irfft(amp * np.exp(1j * rng.uniform(0, 2 * np.pi, f.size)), n)


def add(track, at, sound):
    idx = (int(at * RATE) + np.arange(sound.size)) % track.size
    np.add.at(track, idx, sound)


def cobbles(seconds=4.0):
    """Tyres rattling over setts at about 9 m/s: 0.16 m per row."""
    n = int(seconds * RATE)
    x = band(n, 60, 260) / 1.0
    x = x / x.std() * .30
    hiss = band(n, 700, 2600)
    x += hiss / hiss.std() * .05
    hits = int(seconds * 56)
    for i in range(hits):
        for wheel in (0, .11):
            t = np.arange(int(.045 * RATE)) / RATE
            f = rng.uniform(85, 170)
            knock = np.sin(2 * np.pi * f * t) * np.exp(-t * 75) + rng.normal(0, .35, t.size) * np.exp(-t * 220)
            add(x, (i + rng.uniform(-.25, .25)) * seconds / hits + wheel, knock * rng.uniform(.35, 1.0))
    chain = np.arange(int(.03 * RATE)) / RATE
    for _ in range(26):
        add(x, rng.uniform(0, seconds), np.sin(2 * np.pi * rng.uniform(1900, 3200) * chain) * np.exp(-chain * 150) * rng.uniform(.05, .2))
    save("cobbles.wav", x, .7)


def crowd(seconds=8.0):
    n = int(seconds * RATE)
    x = np.zeros(n)
    for lo, hi, gain in ((260, 700, 1.0), (700, 1500, .75), (1500, 3400, .32)):
        b = band(n, lo, hi)
        swell = 1 + .35 * np.sin(2 * np.pi * np.arange(n) / n * rng.integers(2, 6) + rng.uniform(0, 6))
        x += b / b.std() * gain * swell
    x *= .22
    for _ in range(190):  # voices: a buzzing tone through two formants
        d = rng.uniform(.25, .9)
        t = np.arange(int(d * RATE)) / RATE
        f0 = rng.choice([rng.uniform(140, 230), rng.uniform(260, 430)]) * (1 + .12 * np.sin(np.pi * t / d))
        phase = 2 * np.pi * np.cumsum(f0) / RATE
        v = np.zeros(t.size)
        for formant, w in ((rng.uniform(550, 850), 1.0), (rng.uniform(1050, 1700), .55)):
            for k in range(1, 12):
                v += w * np.exp(-((k * f0.mean() - formant) / 190) ** 2) * np.sin(k * phase)
        add(x, rng.uniform(0, seconds), v * np.sin(np.pi * t / d) ** .6 * rng.uniform(.05, .22))
    for _ in range(420):  # clapping
        t = np.arange(int(.02 * RATE)) / RATE
        add(x, rng.uniform(0, seconds), rng.normal(0, 1, t.size) * np.exp(-t * 320) * rng.uniform(.04, .2))
    for start in (0.6, 4.4):  # cowbells
        for i in range(14):
            t = np.arange(int(.22 * RATE)) / RATE
            bell = sum(np.sin(2 * np.pi * f * t) * w for f, w in ((845, 1), (1230, .7), (2150, .35), (2960, .2))) * np.exp(-t * 17)
            add(x, start + i * .135 + rng.uniform(-.015, .015), bell * rng.uniform(.05, .10))
    save("crowd.wav", x, .75)


def horn():
    """Two-tone car horn of the race caravan: ta-ta-taaa."""
    x = np.zeros(int(1.5 * RATE))
    for at, d in ((0, .12), (.18, .12), (.36, .62)):
        t = np.arange(int(d * RATE)) / RATE
        tone = sum(np.sign(np.sin(2 * np.pi * f * t)) * .3 + np.sin(2 * np.pi * f * t) + .5 * np.sin(4 * np.pi * f * t) for f in (415, 523))
        env = np.minimum(1, np.minimum(t / .012, (d - t) / .03))
        i = int(at * RATE)
        x[i:i + t.size] += tone * env
    save("horn.wav", np.convolve(x, np.ones(4) / 4, "same"), .55)


def helicopter(seconds=3.0):
    """The sound of a cycling classic on television."""
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    beats = int(seconds * 13)
    for i in range(beats):
        k = np.arange(int(.075 * RATE)) / RATE
        add(x, i * seconds / beats, (np.sin(2 * np.pi * 62 * k) + rng.normal(0, .22, k.size)) * np.exp(-k * 42))
    whine = band(n, 480, 900)
    x += whine / whine.std() * .06 + .05 * np.sin(2 * np.pi * round(118 * seconds) / seconds * t)
    save("helicopter.wav", x, .7)


def rain(seconds=5.0):
    n = int(seconds * RATE)
    x = band(n, 900, 6500)
    x = x / x.std() * .25
    low = band(n, 120, 500)
    x += low / low.std() * .10
    for _ in range(900):  # drops on a helmet
        t = np.arange(int(.012 * RATE)) / RATE
        add(x, rng.uniform(0, seconds), np.sin(2 * np.pi * rng.uniform(900, 2600) * t) * np.exp(-t * 420) * rng.uniform(.1, .5))
    save("rain.wav", x, .6)


def twinkle():
    """Small bells going up: the change of shirts."""
    x = np.zeros(int(1.5 * RATE))
    for i, f in enumerate((1047, 1319, 1568, 2093, 2637, 3136)):
        t = np.arange(int(.95 * RATE)) / RATE
        bell = sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for a, m, d in ((1, 1, 5), (.35, 2.76, 11), (.15, 5.4, 20)))
        start = int(i * .062 * RATE)
        x[start:start + t.size] += bell * np.minimum(1, t / .002) * (.75 + .05 * i)
    save("twinkle.wav", x, .5)


def crossing():
    """The bell of a level crossing: ding, ding, ding."""
    x = np.zeros(int(2.0 * RATE))
    t = np.arange(int(.62 * RATE)) / RATE
    ding = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * d) for a, f, d in ((1, 1180, 9), (.6, 1770, 12), (.4, 2950, 18), (.25, 4130, 26)))
    for i in range(4): add(x, i * .5, ding * np.minimum(1, t / .001))
    save("crossing.wav", x, .5)


def train(lead=6.0, length=194.0, mps=34.0):
    """Horn, rush of air and the beat of the axles; the nose passes after `lead` seconds."""
    n = int((lead + length / mps + 4.5) * RATE)
    t = np.arange(n) / RATE
    front, tail = (lead - t) * mps, (lead - t) * mps + length
    gap = np.where(front > 0, front, np.where(tail < 0, -tail, 0.0))
    near = 1 / (1 + (gap / 26) ** 2)
    air = band(n, 90, 1400)
    low = band(n, 35, 120)
    x = (air / air.std() * .5 + low / low.std() * .55) * near
    beat = np.zeros(n)
    k = np.arange(int(.09 * RATE)) / RATE
    thud = (np.sin(2 * np.pi * 95 * k) + rng.normal(0, .5, k.size)) * np.exp(-k * 45)
    for i in range(10):
        for axle in (0.0, 2.6):
            at = lead + (i * 18.8 + 5 + axle) / mps
            if at + .1 < n / RATE: add(beat, at, thud)
    x += beat * 1.1
    for at, d, f in ((1.6, .55, 370), (2.2, .95, 311)):
        k = np.arange(int(d * RATE)) / RATE
        tone = sum(np.sin(2 * np.pi * f * m * k) / m ** .7 for m in (1, 2, 3, 4, 5))
        add(x, at, tone * np.minimum(1, np.minimum(k / .03, (d - k) / .12)) * .34)
    save("train.wav", x * np.minimum(1, np.minimum(t / .4, (n / RATE - t) / 1.0)), .8)


cobbles(); crowd(); horn(); helicopter(); rain(); twinkle(); crossing(); train()
