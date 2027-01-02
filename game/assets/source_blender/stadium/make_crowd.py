"""The public of the stadiums, built from nothing but single voices. Two kinds: throats that only yell (synthesised, see
yell()), and 109 speakers of the VCTK voice who shout a word, pitched up and drawn out like a real shout. Thousands of
them are scattered over the stands, with applause, finger whistles and cowbells. Loops are seamless: whatever runs past the end starts again in front.
Run: python make_crowd.py <folder with the piper voice en_GB-vctk-medium> [folder for the shouts]
Needs numpy, scipy, pyworld, soundfile, piper-tts and ffmpeg."""
import os, subprocess, sys
import numpy as np, pyworld as pw, soundfile as sf
from scipy.signal import butter, fftconvolve, resample_poly, sosfilt

R = 44100
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../stadium"))
rng = np.random.default_rng(51)
WORDS = ["Yeah!", "Hey!", "Allez!", "Wow!", "Bravo!", "Go go go!", "Woo!", "Come on!", "Aah!", "Yes!"]
TALK = ["Well I think he will wait for the last lap, you never know.", "Two beers and a portion of chips please, over here.",
    "Look at that, they are all still together at the back.", "My father used to take me here every single winter."]

def shout(x, r, semis, stretch, widen=1.0):
    """WORLD: higher, longer vowels, and a brighter voice, because that is what shouting is."""
    f0, t = pw.harvest(x, r, f0_floor=70, f0_ceil=500)
    sp, ap = pw.cheaptrick(x, f0, t, r), pw.d4c(x, f0, t, r)
    power = np.sqrt(sp.mean(1)); loud = power / power.max()
    step = np.where((f0 > 0) & (loud > 0.25), 1.0 / stretch, 1.0) # Only the vowels last longer.

    place = [0.0]
    while place[-1] < len(f0) - 1.001: place.append(place[-1] + step[int(place[-1])])
    i = np.array(place); a = i.astype(int); b = np.minimum(a + 1, len(f0) - 1); w = (i - a)[:, None]
    sp, ap = sp[a] * (1 - w) + sp[b] * w, ap[a] * (1 - w) + ap[b] * w
    f = f0[a].copy(); voiced = f > 0
    if not voiced.any(): return x
    mean = np.exp(np.log(f[voiced]).mean())
    rise = np.sin(np.linspace(0.15, 1.0, len(f)) * np.pi) # Up, and down again at the end.
    f[voiced] = mean * (f[voiced] / mean) ** (1.3 * widen) * 2 ** ((semis + 3.0 * rise[voiced] - 1.5) / 12)
    q = np.fft.rfftfreq((sp.shape[1] - 1) * 2, 1 / r)
    sp = sp * 10 ** ((9.0 * np.exp(-((np.log2(np.maximum(q, 50) / 2400)) ** 2) / 1.2)) / 10)
    return pw.synthesize(np.ascontiguousarray(np.clip(f, 0, 900)), np.ascontiguousarray(sp), np.ascontiguousarray(ap), r)

def voices(model, folder):
    from piper import PiperVoice, SynthesisConfig
    name = "en_GB-vctk-medium"
    os.makedirs(folder, exist_ok=True)
    voice = None
    bank = {"shout": [], "woo": [], "talk": []}
    for sid in range(109):
        for k, text in enumerate(WORDS + TALK[sid % 4:sid % 4 + 1]):
            path = f"{folder}/{sid}_{k}.wav"
            if not os.path.exists(path):
                voice = voice or PiperVoice.load(f"{model}/{name}.onnx", config_path=f"{model}/{name}.onnx.json")
                x = np.concatenate([c.audio_float_array for c in voice.synthesize(text, syn_config=SynthesisConfig(speaker_id=sid, length_scale=1.0, noise_scale=.8, noise_w_scale=.9))]).astype(float)
                talk = k >= len(WORDS)
                if not talk: x = shout(x, 22050, rng.uniform(3, 9), rng.uniform(1.3, 3.2))
                x = resample_poly(x, 2, 1); sf.write(path, x / abs(x).max() * .9, R)
            x = sf.read(path)[0]
            loud = np.flatnonzero(abs(x) > .05)
            if len(loud) == 0: continue
            x = x[max(0, loud[0] - 400):loud[-1] + 2000]; x = x / (np.sqrt((x ** 2).mean()) + 1e-6) * .1
            n = min(len(x) // 3, 900); x[:n] *= np.linspace(0, 1, n); x[-n:] *= np.linspace(1, 0, n)
            bank["talk" if k >= len(WORDS) else "woo" if k in (3, 6, 8) else "shout"].append(x)
    return bank

VOWELS = {"a": (850, 1350, 2800, 3900), "o": (600, 1000, 2700, 3800), "u": (420, 900, 2500, 3700), "e": (600, 1900, 2800, 3900), "ae": (780, 1750, 2750, 4000)}

def yell():
    """A throat and a mouth: wooo, yeaaah, aaaah. Hoarse, sliding, never straight."""
    d = rng.uniform(.7, 2.6); n = int(R * d); t = np.linspace(0, 1, n); woman = rng.random() < .45
    top = rng.uniform(520, 980) if woman else rng.uniform(300, 620)
    glide = [.72 + .28 * np.sin(np.pi * np.minimum(1, t * 1.25)) ** .7, 1 - .28 * t ** 1.5, .7 + .3 * np.minimum(1, t * 5) - .12 * t, .8 + .2 * np.sin(np.pi * t)][rng.integers(4)]
    f = top * glide * (1 + .018 * np.sin(2 * np.pi * rng.uniform(4.5, 7) * t * d + rng.uniform(0, 6)))
    knots = int(d * 60) + 2; f = f * (1 + np.interp(t, np.linspace(0, 1, knots), rng.normal(0, .016, knots)))
    phase = np.cumsum(f) / R; x = np.zeros(n)
    for k in range(1, int(9000 / top) + 1): x += np.cos(2 * np.pi * k * phase + .35 * k * k) * k ** -.7
    x *= 1 - rng.uniform(.1, .6) * .5 * (1 + np.sin(np.pi * phase + rng.uniform(0, 6))) # Hoarse: half the pitch growls along.
    x = x / np.sqrt((x ** 2).mean()) + rng.normal(size=n) * rng.uniform(.25, .8)
    first, last = rng.choice(list(VOWELS), 2, replace=False); size = (1.17 if woman else 1.0) * rng.uniform(.93, 1.08)
    y, B = np.zeros(n), 2048; w, q = np.hanning(B), np.fft.rfftfreq(B, 1 / R)
    for i in range(0, n - B, B // 2):
        mix = np.clip((i / n - .12) / .3, 0, 1); g = np.full(len(q), .014)
        for j, (a, b) in enumerate(zip(VOWELS[first], VOWELS[last])): g += (1, .9, .9, .6)[j] / (1 + ((q - ((1 - mix) * a + mix * b) * size) / (170, 220, 340, 500)[j]) ** 2)
        y[i:i + B] += np.fft.irfft(np.fft.rfft(x[i:i + B] * w) * g)
    y *= np.minimum(1, t * d / rng.uniform(.04, .16)) * np.minimum(1, (1 - t) * d / rng.uniform(.12, .5)) * (1 - .35 * t)
    return y / np.sqrt((y ** 2).mean()) * .1

def band(x, lo, hi, order=2): return sosfilt(butter(order, [lo, hi], "band", fs=R, output="sos"), x, axis=0)
def low(x, f, order=2): return sosfilt(butter(order, f, "low", fs=R, output="sos"), x, axis=0)

def put(out, x, at, gain, pan, wrap=True):
    """Equal power, with a little delay on the far ear."""
    a = (pan + 1) * np.pi / 4
    for side, g, late in ((0, np.cos(a), max(0, pan)), (1, np.sin(a), max(0, -pan))):
        i = int(at) + int(late * 26)
        if wrap: np.add.at(out[:, side], (i + np.arange(len(x))) % len(out), x * gain * g)
        else:
            n = min(len(x), len(out) - i)
            if n > 0: out[i:i + n, side] += x[:n] * gain * g

def scatter(out, bank, rate, envelope=None, wrap=True, speed=(.9, 1.15)):
    """Voices all over the stands: near ones few, loud and clear, far ones many, soft and dull."""
    seconds = len(out) / R
    layers = [out * 0 for _ in range(3)]
    for k in range(rng.poisson(rate * seconds)):
        t = rng.uniform(0, seconds)
        if envelope is not None and rng.random() > envelope(t): continue
        x = bank[rng.integers(len(bank))]; s = rng.uniform(*speed)
        x = np.interp(np.arange(0, len(x) - 1, s), np.arange(len(x)), x)
        far = rng.random() ** .6 # 0 = the front row
        put(layers[min(2, int(far * 3))], x, t * R, (1 / (1 + 5 * far)) * 10 ** (rng.normal(0, 3) / 20), rng.uniform(-1, 1), wrap)
    for layer, cut in zip(layers, (11000, 5500, 3200)): out += low(layer, cut, 1)

def clap():
    n = int(R * .03); t = np.arange(n) / R
    x = rng.normal(size=n) * np.exp(-t * rng.uniform(170, 420))
    return band(x, rng.uniform(600, 1100), rng.uniform(2300, 5200), 1) * 1.4

def applause(out, people, envelope=None, wrap=True):
    seconds = len(out) / R; kit = [clap() for _ in range(80)]; layer = out * 0
    for p in range(people):
        period, t, far, pan, hand = rng.uniform(.19, .34), rng.uniform(0, .3), rng.random() ** .6, rng.uniform(-1, 1), kit[rng.integers(80)]
        while t < seconds:
            if envelope is None or rng.random() < envelope(t): put(layer, hand, t * R, .5 / (1 + 4 * far) * rng.uniform(.7, 1), pan, wrap)
            t += period * rng.normal(1, .06)
    out += low(layer, 7500, 1)

def whistle(kind):
    """Two fingers: up and down, or one long note with a tail."""
    d = rng.uniform(.35, .9); t = np.linspace(0, 1, int(R * d)); base = rng.uniform(1900, 2900)
    f = base * (1 + [.35 * np.sin(np.pi * t), .22 * t ** 2, .3 * (t > .4) * np.minimum(1, (t - .4) * 8)][kind]) * (1 + .006 * np.sin(2 * np.pi * 27 * t * d))
    x = np.sin(2 * np.pi * np.cumsum(f) / R) + .12 * np.sin(4 * np.pi * np.cumsum(f) / R) + band(rng.normal(size=len(t)), 1800, 4200, 1) * .12
    return x * np.minimum(1, np.minimum(t * 14, (1 - t) * 9)) * .1

def cowbell():
    n = int(R * .35); t = np.arange(n) / R
    parts = [(rng.uniform(560, 640), 1), (rng.uniform(820, 900), .8), (rng.uniform(1480, 1600), .5), (rng.uniform(2300, 2600), .35), (rng.uniform(3500, 3900), .2)]
    return sum(g * np.sin(2 * np.pi * f * t) * np.exp(-t * (9 + 5 * i)) for i, (f, g) in enumerate(parts)) * .05

def extras(out, whistles, bells, envelope=None, wrap=True):
    seconds = len(out) / R
    for k in range(rng.poisson(whistles * seconds)):
        t = rng.uniform(0, seconds - (0 if wrap else 1))
        if envelope is None or rng.random() < envelope(t): put(out, whistle(rng.integers(3)), t * R, rng.uniform(.10, .45), rng.uniform(-1, 1), wrap)
    for k in range(rng.poisson(bells * seconds)):
        t, pan, gain, beat = rng.uniform(0, seconds - (0 if wrap else 1)), rng.uniform(-1, 1), rng.uniform(.15, .6), rng.uniform(.11, .17)
        hit = cowbell()
        for i in range(rng.integers(5, 14)):
            if wrap or t + i * beat < seconds - .5: put(out, hit, (t + i * beat * rng.normal(1, .03)) * R, gain * rng.uniform(.6, 1), pan, wrap)

def hall(out, seconds=1.1, wet=.35, wrap=True):
    """The roof over the stands. The big echo of each stadium itself is added in the game."""
    n = int(R * seconds); t = np.arange(n) / R
    for side in (0, 1):
        tail = low(rng.normal(size=n) * 10 ** (-3 * t / seconds), 4200, 1); tail[:int(.012 * R)] = 0; tail /= np.sqrt((tail ** 2).sum())
        x = np.tile(out[:, side], 2) if wrap else np.concatenate([out[:, side], np.zeros(n)])
        y = fftconvolve(x, tail)[:len(x)]
        out[:, side] = (1 - wet) * out[:, side] + wet * (y[len(out):] if wrap else y[:len(out)])

def save(name, x, level, quality=4):
    if os.environ.get("ONLY", name) != name: return
    """Level = loudness of the recording, dB RMS over its loudest second."""
    x = x - x.mean(0); k = R; e = np.convolve((x ** 2).mean(1), np.ones(k) / k, "valid").max() ** .5 if len(x) > k else np.sqrt((x ** 2).mean())
    x = x * 10 ** (level / 20) / e; x = np.where(abs(x) > .7, np.sign(x) * (.7 + .28 * np.tanh((abs(x) - .7) / .28)), x)
    sf.write("/tmp/_c.wav", x, R); os.makedirs(OUT, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "/tmp/_c.wav", "-c:a", "libvorbis", "-q:a", str(quality), f"{OUT}/{name}.ogg"], check=True)
    print(f"{name:12s} {len(x)/R:5.1f} s  peak {abs(x).max():.2f}  {os.path.getsize(f'{OUT}/{name}.ogg')/1024:.0f} kB", flush=True)

def rms(x): return np.sqrt((x ** 2).mean())

def stands(seconds, yells, shouts, hands, whistles, bells, wave=None, wrap=True, clap_wave=None, hand_level=.35, whistle_level=.2, echo=1.3):
    """Yells and shouts per second, pairs of hands, whistles and cowbells per second; the last three relative to the voices."""
    x = np.zeros((int(R * seconds), 2)); scatter(x, YELLS, yells, wave, wrap, (.9, 1.12)); scatter(x, SHOUTS, shouts, wave, wrap, (1.0, 1.4))
    x /= rms(x)
    for level, make in ((whistle_level, lambda y: extras(y, whistles, bells, wave, wrap)), (hand_level, lambda y: applause(y, hands, clap_wave or wave, wrap))):
        y = x * 0; make(y)
        if y.any(): x += level * y / rms(y)
    hall(x, echo, .38, wrap)
    if not wrap: x[-R:] *= np.linspace(1, 0, R)[:, None]
    return x

def main():
    global YELLS, SHOUTS
    bank = voices(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "/tmp/shouts")
    YELLS, SHOUTS = [yell() for _ in range(320)], bank["shout"] + bank["woo"]
    # Loops. Waiting: everybody talks, now and then a yell. Racing: loud. And when it matters: everybody, as hard as they can.
    x = np.zeros((R * 23, 2)); scatter(x, bank["talk"], 110, speed=(.85, 1.25)); y = x * 0; scatter(y, SHOUTS, 9); scatter(y, YELLS, 6); applause(y, 25); extras(y, .2, .04); hall(y, 1.6, .75); x = x / rms(x) + .5 * y / rms(y); hall(x, 1.4, .5); save("murmur", x, -24)
    save("cheer", stands(19, 34, 13, 60, 1.1, .2, hand_level=.25), -19)
    save("roar", stands(13, 62, 30, 110, 5.5, .6, hand_level=.3, whistle_level=.34), -15)
    for k in range(3): # The stands jump up: a sprint won, a lap gained, the finish.
        up = rng.uniform(.18, .32)
        wave = lambda t: min(1, (t / up) ** 1.5) * (1 if t < 2.2 else max(0, 1 - (t - 2.2) / 5.2) ** 1.6)
        save(f"burst_{k + 1}", stands(8.5, 190, 60, 150, 4, .5, wave, False, lambda t: min(1, t / 1.2) * max(0, 1 - max(0, t - 4) / 4.3)), -12.5)
    for k in range(2): # Somebody is out: ooh, and then a warm hand.
        ooh = lambda t: 1.0 if t < .45 else 0.0
        x = np.zeros((int(R * 6.5), 2)); falling = [np.interp(np.cumsum(np.linspace(.95, .62, int(len(v) * 1.2))), np.arange(len(v)), v, right=0) for v in YELLS + bank["woo"]]
        scatter(x, falling, 260, ooh, False, (.8, 1.0)); x /= rms(x); y = x * 0; applause(y, 110, lambda t: np.clip((t - .8) / .7, 0, 1) * max(0, 1 - max(0, t - 3) / 3.2), False); x += .5 * y / rms(y); hall(x, 1.3, .38, False)
        x[-R:] *= np.linspace(1, 0, R)[:, None]; save(f"out_{k + 1}", x, -16)
    fade = lambda t: max(0, 1 - t / 8)
    save("applause", stands(10.5, 16, 7, 210, .9, .1, fade, False, lambda t: min(1, t / .7) * max(0, 1 - max(0, t - 5) / 5), 1.3), -17)
    # Hands together, faster and faster: the sprint is coming.
    x = np.zeros((R * 8, 2)); t, gap = .1, .56; kit = [clap() for _ in range(80)]
    while t < 7.4:
        for p in range(130): put(x, kit[p % 80], (t + rng.normal(0, .022)) * R, rng.uniform(.25, .6) / (1 + 3 * rng.random()), rng.uniform(-1, 1), False)
        t += gap; gap = max(.2, gap * .945)
    x /= rms(x); y = x * 0; scatter(y, YELLS + SHOUTS, 34, lambda t: t / 8, False); x += .8 * y / rms(y); hall(x, 1.2, .35, False); x[-R // 2:] *= np.linspace(1, 0, R // 2)[:, None]; save("clapping", x, -17)

if __name__ == "__main__": main()
