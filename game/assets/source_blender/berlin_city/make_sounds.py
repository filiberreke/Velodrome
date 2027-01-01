"""Sounds for the evening round of Berlin, synthesised (no recordings): Leo, a bear who is
late and then of bronze, and the hum of the city. The song of the club is a real one: see_my_back.ogg. Run: python make_sounds.py   (needs numpy). Loops are seamless."""
import os, wave
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../berlin_city')
RATE = 22050
rng = np.random.default_rng(1844)


# As in ../roubaix_tour/make_sounds.py. Do not import that one: it makes its sounds at once.
def save(name, x, peak=.8):
    x = x / np.abs(x).max() * peak
    with wave.open(os.path.join(OUT, name), 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE); f.writeframes((x * 32767).astype('<i2').tobytes())


def band(n, lo, hi):
    f = np.fft.rfftfreq(n, 1 / RATE); amp = np.exp(-(np.log(np.maximum(f, 1) / np.sqrt(lo * hi)) / np.log(np.sqrt(hi / lo)) * 1.2) ** 2)
    return np.fft.irfft(amp * np.exp(1j * rng.uniform(0, 2 * np.pi, f.size)), n)


def add(track, at, sound): np.add.at(track, (int(at * RATE) + np.arange(sound.size)) % track.size, sound)


def voice(seconds, pitch, open_, rough):
    """A big throat: a buzzing tone, torn by noise, through moving formants."""
    n = int(seconds * RATE); t = np.arange(n) / RATE
    wobble = np.interp(t, np.linspace(0, seconds, 40), rng.normal(0, .05, 40))
    phase = 2 * np.pi * np.cumsum(np.interp(t / seconds, np.linspace(0, 1, len(pitch)), pitch) * (1 + wobble)) / RATE
    buzz = sum(np.sin(phase * k + rng.uniform(0, 6)) / k ** .8 for k in range(1, 26))
    flutter = .62 + .38 * np.sin(2 * np.pi * np.cumsum(24 + 8 * wobble * 10) / RATE)
    x = (buzz * (1 - rough) + rng.normal(0, 3.2, n) * rough) * flutter
    f = np.fft.rfftfreq(n, 1 / RATE); out = np.zeros(n)
    for centre, wide, gain in ((190, 110, 1.0), (430, 160, .8), (900, 300, .42), (2100, 700, .12)):
        out += np.fft.irfft(np.fft.rfft(x) * np.exp(-((f - centre * open_) / wide) ** 2), n) * gain
    return out


def shape(x, points): return x * np.interp(np.linspace(0, 1, x.size), [p[0] for p in points], [p[1] for p in points])


def roar():
    x = shape(voice(2.7, [62, 104, 118, 92, 70, 52], 1.15, .34), [(0, 0), (.10, .5), (.24, 1), (.55, .85), (.8, .35), (1, 0)])
    tail = np.zeros(int(4.4 * RATE)); tail[:x.size] += x
    for at, g in ((3.0, .42), (3.6, .28)):
        y = shape(voice(.5, [74, 56, 48], .95, .30), [(0, 0), (.2, 1), (1, 0)]) * g * np.abs(x).max() / 1.0; i = int(at * RATE); y = y / max(1e-9, np.abs(y).max()) * np.abs(x).max() * g; tail[i:i + y.size] += y
    save('roar.wav', np.tanh(tail / np.abs(tail).max() * 2.2), .85)


def growl():
    x = shape(voice(1.9, [44, 50, 47, 40], .82, .26), [(0, 0), (.2, .8), (.6, 1), (1, 0)]); save('growl.wav', np.tanh(x / np.abs(x).max() * 1.6), .7)


def grunt():
    """Caught with his mouth full: two short breaths and off he goes."""
    x = np.zeros(int(1.5 * RATE))
    for at, seconds, pitch, g in ((0, .42, [58, 92, 70], 1.0), (.50, .30, [66, 84, 60], .7), (.95, .26, [62, 78, 56], .5)):
        y = shape(voice(seconds, pitch, .88, .42), [(0, 0), (.15, 1), (.5, .8), (1, 0)]); i = int(at * RATE); x[i:i + y.size] += y / np.abs(y).max() * g
    save('grunt.wav', np.tanh(x * 1.7), .75)


def bronze():
    """Three hundred kilos of statue, back on its stone: a thud, and the metal sings on."""
    n = int(2.6 * RATE); t = np.arange(n) / RATE
    x = np.sin(2 * np.pi * (52 * t + 26 * .05 * (1 - np.exp(-t / .05)))) * np.exp(-t / .11) * 1.5 + rng.normal(0, 1, n) * np.exp(-t / .012) * .5
    for f, g, long in ((148, .55, .95), (233, .42, .80), (371, .34, .62), (512, .22, .48), (743, .16, .34), (1090, .10, .22), (1630, .06, .13)):
        x += g * (np.sin(2 * np.pi * f * t) + .6 * np.sin(2 * np.pi * f * 1.006 * t + 1)) * np.exp(-t / long)
    save('bronze.wav', np.tanh(shape(x, [(0, 1), (.85, 1), (1, 0)]) * .9), .8)


def city(seconds=9.0):
    n = int(seconds * RATE); x = np.zeros(n)
    for lo, hi, g in ((40, 160, 1.0), (160, 520, .42), (520, 1500, .10)): b = band(n, lo, hi); x += b / b.std() * g
    x *= .2 * (1 + .25 * np.sin(2 * np.pi * np.arange(n) / n * 2))
    t = np.arange(int(1.3 * RATE)) / RATE
    for at, a, b, g in ((2.1, 640, 660, .05), (6.4, 560, 540, .035)): add(x, at, np.sin(2 * np.pi * np.interp(t, [0, 1.3], [a, b]) * t) * np.sin(np.pi * t / 1.3) ** 2 * g)  # a tram bell, far away
    save('city.wav', x, .6)


if __name__ == '__main__':
    roar(); growl(); city(); grunt(); bronze()
