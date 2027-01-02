"""Music for the loudspeakers during the races: six instrumental tracks of a minute, two for each language.
Ghent: brass and a party beat. Roubaix and the Vélodrome: a musette accordion that went out dancing. Berlin: the
techno of the sixdays. All written for the game, so no rights to clear. Mono, like loudspeakers in a hall. Seamless.
Run: python make_music.py   (needs numpy, scipy, soundfile and ffmpeg)"""
import os, subprocess, sys
import numpy as np, soundfile as sf
from scipy.signal import butter, sosfilt

R = 44100
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../stadium/music"))
rng = np.random.default_rng(2027)
_ = None

def filt(x, kind, f, order=2): return sosfilt(butter(order, f, kind, fs=R, output="sos"), x)
def hz(m): return 440.0 * 2 ** ((m - 69) / 12)

TABLES = {}
def wave(shape, f, n, detune=0.0, phase=None):
    """Band limited: no harmonic above 16 kHz."""
    f = f * 2 ** (detune / 1200); k = max(1, int(16000 / f)); k = min(k, 2 ** int(np.log2(k)) if k > 64 else k); key = (shape, k)
    if key not in TABLES:
        t = np.arange(4096) / 4096; y = np.zeros(4096)
        for h in range(1, k + 1):
            if shape == "saw": y += np.sin(2 * np.pi * h * t) / h
            elif shape == "square" and h % 2: y += np.sin(2 * np.pi * h * t) / h
            elif shape == "reed": y += np.sin(2 * np.pi * h * t + h * h * .7) * (1.0 if h % 2 else .55) / h ** .8 * np.exp(-h / 22)
        TABLES[key] = np.append(y / abs(y).max(), y[0] / abs(y).max())
    return np.interp(((rng.random() if phase is None else phase) + np.arange(n) * f / R) % 1.0 * 4096, np.arange(4097), TABLES[key])

def env(n, a, d, s, r):
    """Attack, decay, sustain level, release; seconds. The release comes after the n samples of the note."""
    t = np.arange(n + int(r * R)) / R; hold = n / R
    e = np.minimum(1, t / a) * (s + (1 - s) * np.exp(-np.maximum(0, t - a) / d)); last = np.interp(hold, t, e)
    return np.where(t > hold, last * np.maximum(0, 1 - (t - hold) / r) ** 2, e)

def sweep(x, start, end, time):
    """A low pass that closes: short blocks, overlapped."""
    B = 1024; w = np.hanning(B); y = np.zeros(len(x) + B); q = np.fft.rfftfreq(B, 1 / R); x = np.concatenate([np.zeros(B // 2), x, np.zeros(B)])
    for i in range(0, len(y) - B, B // 2):
        f = end + (start - end) * np.exp(-max(0, i - B // 2) / R / time); y[i:i + B] += np.fft.irfft(np.fft.rfft(x[i:i + B] * w) / np.sqrt(1 + (q / f) ** 6))
    return y[B // 2:B // 2 + len(x) - B - B // 2]

def brass(m, n):
    e = env(n, .018, .12, .7, .08); x = sum(wave("saw", hz(m), len(e), d) for d in (-9, 0, 8)) + .5 * wave("saw", hz(m - 12), len(e), 3)
    return sweep(x, 5200, 1500, .16)[:len(e)] * e * .30
def lead(m, n):
    e = env(n, .008, .25, .75, .14); return filt(sum(wave("saw", hz(m), len(e), d) for d in (-19, -11, -4, 0, 5, 12, 20)) + .6 * wave("square", hz(m + 12), len(e)), "low", 7500) * e * .15
def musette(m, n):
    """Three reeds, two of them out of tune: that is the whole secret of Paris."""
    e = env(n, .03, .5, .85, .07); return (wave("reed", hz(m), len(e), -16) + wave("reed", hz(m), len(e), 0) + wave("reed", hz(m), len(e), 17) + .35 * wave("reed", hz(m - 12), len(e))) * e * .24
def organ(m, n):
    e = env(n, .006, .2, .65, .05); t = np.arange(len(e)) / R
    return sum(g * np.sin(2 * np.pi * hz(m) * h * t) for h, g in ((1, 1), (2, .7), (3, .5), (4, .35), (6, .2), (8, .15))) * e * .26
def pluck(m, n):
    e = env(n, .003, .10, .0, .06); return sweep(wave("saw", hz(m), len(e), -6) + wave("square", hz(m), len(e), 6), 6000, 500, .07)[:len(e)] * e * .42
def pad(m, n):
    e = env(n, .12, 1, .9, .3); return filt(sum(wave("saw", hz(m), len(e), d) for d in (-14, -5, 6, 15)), "low", 2200) * e * .085
def bass(m, n):
    e = env(n, .004, .16, .55, .03); return (sweep(wave("saw", hz(m), len(e), 0, 0), 1800, 320, .09)[:len(e)] * .8 + wave("square", hz(m), len(e), 0, 0) * .2 + np.sin(2 * np.pi * hz(m) * np.arange(len(e)) / R) * .7) * e * .40
def acid(m, n):
    e = env(n, .003, .13, .3, .03); x = sweep(wave("saw", hz(m), len(e), 0, 0), 4200, 350, .06)[:len(e)]; return np.tanh(filt(x, "band", [180, 2600]) * 3) * e * .32

def kick():
    t = np.arange(int(R * .28)) / R; f = 46 + 130 * np.exp(-t * 42); return np.tanh(2.2 * np.sin(2 * np.pi * np.cumsum(f) / R) * np.exp(-t * 9)) * .75 + rng.normal(size=len(t)) * np.exp(-t * 500) * .15
def clap():
    t = np.arange(int(R * .22)) / R; e = sum(np.exp(-np.maximum(0, t - d) * 120) * (t >= d) for d in (0, .011, .023)) * .5 + np.exp(-t * 22) * .5; return filt(rng.normal(size=len(t)) * e, "band", [900, 6000]) * .5
def hat(open_=False):
    t = np.arange(int(R * (.2 if open_ else .05))) / R; return filt(rng.normal(size=len(t)) * np.exp(-t * (16 if open_ else 75)), "high", 7000) * (.20 if open_ else .15)
def crash():
    t = np.arange(int(R * 1.8)) / R; return filt(rng.normal(size=len(t)) * np.exp(-t * 2.4), "high", 4500) * .22
def tom(f):
    t = np.arange(int(R * .2)) / R; return np.sin(2 * np.pi * (f * t + 8 * (1 - np.exp(-t * 20)) / 20)) * np.exp(-t * 14) * .5

class Track:
    def __init__(self, bpm, bars):
        self.beat = 60 / bpm; self.n = int(round(bars * 4 * self.beat * R)); self.bars = bars; self.tone = np.zeros(self.n); self.drum = np.zeros(self.n); self.kicks = []
    def add(self, bus, x, beat, gain=1.0):
        i = int(round(beat * self.beat * R)); np.add.at(bus, (i + np.arange(len(x))) % self.n, x * gain)
    def line(self, sound, bar, notes, gain=1.0, shift=0, steps=8, length=.92):
        """One bar per string: a number is a note, - holds it, . is a rest."""
        unit = 4 / steps; flat = [w for b in notes for w in b.split()]
        for i, w in enumerate(flat):
            if w in "-.": continue
            j = i + 1
            while j < len(flat) and flat[j] == "-": j += 1
            self.add(self.tone, sound(int(w) + shift, int((j - i) * unit * length * self.beat * R)), bar * 4 + i * unit, gain)
    def chords(self, sound, bar, names, rhythm, gain=1.0, shift=0):
        for b, chord in enumerate(names):
            for at, length in rhythm:
                for m in CHORDS[chord]: self.add(self.tone, sound(m + shift, int(length * self.beat * R * .92)), (bar + b) * 4 + at, gain)
    def low(self, sound, bar, names, pattern, gain=1.0):
        """pattern: (beat, length, step above the root)."""
        for b, chord in enumerate(names):
            for at, length, step in pattern: self.add(self.tone, sound(ROOTS[chord] + step, int(length * self.beat * R * .9)), (bar + b) * 4 + at, gain)
    def beat4(self, bar, bars, claps=True, hats=True, fill=True, kicks=True):
        for b in range(bars):
            for q in range(4):
                at = (bar + b) * 4 + q
                if kicks: self.add(self.drum, kick(), at); self.kicks.append(at)
                if claps and q % 2: self.add(self.drum, clap(), at)
                if hats:
                    self.add(self.drum, hat(True), at + .5)
                    for s in (.25, .75): self.add(self.drum, hat(), at + s, .7)
        if fill:
            end = (bar + bars) * 4
            for i, f in enumerate((210, 210, 165, 165, 120, 120, 95, 95)): self.add(self.drum, tom(f), end - 2 + i * .25, .7 + .05 * i)
            self.add(self.drum, crash(), end)
    def save(self, name):
        duck = np.ones(self.n); t = np.arange(int(.3 * R)) / R; dip = 1 - .62 * np.exp(-t * 11)
        for at in self.kicks: i = (int(round(at * self.beat * R)) + np.arange(len(dip))) % self.n; duck[i] = np.minimum(duck[i], dip)
        x = self.tone * duck; room = np.zeros(self.n) # An echo in time with the music.
        for k, g in ((.75, .22), (1.5, .11), (2.25, .05)): room += np.roll(x, int(k * self.beat * R)) * g
        x = x + room + self.drum; X = np.fft.rfft(x); q = np.fft.rfftfreq(self.n, 1 / R); x = np.fft.irfft(X * (q > 32), self.n)
        x = np.tanh(x / np.sqrt((x ** 2).mean()) * .30) * .95
        os.makedirs(OUT, exist_ok=True); sf.write("/tmp/_m.wav", x, R)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "/tmp/_m.wav", "-c:a", "libvorbis", "-q:a", "4", f"{OUT}/{name}.ogg"], check=True)
        print(f"{name}  {self.n / R:.1f} s  rms {20 * np.log10(np.sqrt((x ** 2).mean())):.1f} dB  {os.path.getsize(f'{OUT}/{name}.ogg') / 1024:.0f} kB", flush=True)

CHORDS = {"F": (53, 57, 60, 65), "Dm": (50, 57, 62, 65), "Bb": (53, 58, 62, 65), "C": (52, 55, 60, 64), "Gm": (55, 58, 62, 67), "A7": (52, 55, 57, 61), "Am": (52, 57, 60, 64), "G": (50, 55, 59, 62),
    "D": (54, 57, 62, 66), "Em": (52, 55, 59, 64), "Am7": (55, 57, 60, 64), "Dm7": (53, 57, 60, 62), "G7": (53, 55, 59, 62), "Cmaj7": (52, 55, 59, 60), "E7": (52, 56, 59, 62)}
ROOTS = {"F": 41, "Dm": 38, "Bb": 46, "C": 36, "Gm": 43, "A7": 45, "Am": 45, "G": 43, "D": 38, "Em": 40, "Am7": 45, "Dm7": 38, "G7": 43, "Cmaj7": 36, "E7": 40}
OFF = [(.5, .45), (1.5, .45), (2.5, .45), (3.5, .45)]; STAB = [(0, .4), (.75, .4), (1.5, .8), (3, .4), (3.5, .4)]; HOLD = [(0, 4)]
PUMP = [(.5, .45, 0), (1.5, .45, 0), (2.5, .45, 0), (3.5, .45, 0)]; WALK = [(0, .5, 0), (.5, .45, 12), (1, .5, 0), (1.5, .45, 12), (2, .5, 7), (2.5, .45, 12), (3, .5, 0), (3.5, .45, 12)]
OOM = [(0, .8, 0), (1, .4, 12), (2, .8, 7), (3, .4, 12)]; ROLL = [(.25, .22, 0), (.5, .22, 0), (.75, .22, 12), (1.25, .22, 0), (1.5, .22, 0), (1.75, .22, 12), (2.25, .22, 0), (2.5, .22, 0), (2.75, .22, 12), (3.25, .22, 0), (3.5, .22, 7), (3.75, .22, 12)]

def gent_1():
    t = Track(130, 32); a = ["F", "F", "Dm", "Dm", "Bb", "Bb", "C", "C"]; b = ["F", "C", "Dm", "Bb"] * 2
    riff = ["72 - 72 69 - 72 74 72", "69 - 65 - 67 69 - -", "74 - 74 72 - 74 76 77", "74 - 69 - 72 74 - -", "77 - 77 76 - 74 72 74", "70 - 74 - 77 74 - -", "76 - 76 74 - 72 74 76", "79 - 76 - 72 - 67 -"]
    sing = ["77 - - - 76 - 74 -", "76 - - - 72 - - -", "74 - - - 72 - 69 -", "74 - - - 77 - - -", "81 - - - 79 - 77 -", "79 - - - 76 - - -", "77 - 76 - 74 - 72 -", "74 - 77 - 82 - - -"]
    t.beat4(0, 8); t.low(bass, 0, a, WALK); t.chords(organ, 0, a, OFF, .5)
    t.beat4(8, 8); t.low(bass, 8, a, WALK); t.chords(pad, 8, a, HOLD, .9); t.line(brass, 8, riff); t.line(brass, 8, riff, .5, -12)
    t.beat4(16, 8, kicks=False, hats=False); t.chords(pad, 16, b, HOLD, 1.2); t.low(bass, 16, b, HOLDB); t.line(lead, 16, sing, .9)
    t.beat4(24, 8); t.low(bass, 24, b, WALK); t.chords(organ, 24, b, OFF, .5); t.line(lead, 24, sing, .8); t.line(brass, 24, sing, .7, -12); t.chords(brass, 24, b, [(3.5, .4)], .4)
    t.save("nl_1")

def gent_2():
    t = Track(126, 32); a = ["G", "D", "Em", "C"] * 2
    tune = ["79 . 79 - 78 79 - -", "81 . 78 - 74 - . .", "79 . 79 - 78 76 - -", "74 - 76 - 72 - . .", "79 . 79 - 81 83 - -", "81 . 78 - 81 - . .", "83 - 81 - 79 - 78 -", "76 - 79 - 84 - 83 -"]
    hey = ["67 . . 67 . . 71 .", "69 . . 69 . . 66 .", "67 . . 67 . . 71 .", "67 . . 64 . 67 . ."] * 2
    t.beat4(0, 8); t.low(bass, 0, a, OOM); t.chords(organ, 0, a, STAB, .55); t.line(brass, 0, hey, .6)
    t.beat4(8, 8); t.low(bass, 8, a, WALK); t.chords(organ, 8, a, STAB, .5); t.line(organ, 8, tune, 1.1); t.line(lead, 8, tune, .45)
    t.beat4(16, 8, hats=False); t.low(bass, 16, a, PUMP); t.line(brass, 16, hey, .9); t.line(brass, 16, hey, .5, 12); t.chords(pad, 16, a, HOLD)
    t.beat4(24, 8); t.low(bass, 24, a, WALK); t.chords(organ, 24, a, STAB, .4); t.line(brass, 24, tune, .9); t.line(lead, 24, tune, .5, -12); t.chords(pad, 24, a, HOLD, .8)
    t.save("nl_2")

def france_1():
    t = Track(128, 32); a = ["Dm", "Dm", "Gm", "Gm", "A7", "A7", "Dm", "Dm"]; b = ["F", "F", "C", "C", "Gm", "A7", "Dm", "Dm"]
    turn = ["74 - 77 74 81 - 77 74", "76 74 73 74 77 - 74 -", "79 - 82 79 86 - 82 79", "81 79 78 79 82 - 79 -", "81 - 79 76 73 - 76 79", "82 81 79 76 73 - 69 -", "74 76 77 79 81 - 77 -", "74 - 69 - 74 - - -"]
    sing = ["81 - - 79 81 - 84 -", "81 - 77 - 72 - - -", "79 - - 77 79 - 82 -", "79 - 76 - 72 - - -", "82 - - 81 79 - 77 -", "76 - 73 - 76 - 79 -", "77 - 76 - 74 - 73 -", "74 - - - 74 - . ."]
    t.beat4(0, 8); t.low(bass, 0, a, OOM); t.chords(musette, 0, a, OFF, .32)
    t.beat4(8, 8); t.low(bass, 8, a, OOM); t.chords(musette, 8, a, OFF, .25); t.line(musette, 8, turn, 1.25)
    t.beat4(16, 8, kicks=False, hats=False); t.low(bass, 16, b, OOM); t.chords(pad, 16, b, HOLD, 1.1); t.line(musette, 16, sing, 1.3)
    t.beat4(24, 8); t.low(bass, 24, b, WALK); t.chords(musette, 24, b, OFF, .22); t.line(musette, 24, sing, 1.15); t.line(lead, 24, sing, .55); t.chords(pad, 24, b, HOLD, .7)
    t.save("fr_1")

def france_2():
    t = Track(124, 32); a = ["Am7", "Dm7", "G7", "Cmaj7", "F", "Dm7", "E7", "E7"]
    tune = ["76 - . 76 79 - 76 -", "77 - . 74 72 - - -", "74 - . 74 77 - 74 -", "76 - . 72 71 - - -", "72 - . 72 76 - 81 -", "79 - 77 - 74 - 77 -", "76 - . 75 76 - 80 -", "83 - 80 - 76 - . ."]
    t.beat4(0, 8); t.low(bass, 0, a, ROLL); t.chords(pluck, 0, a, STAB, .6)
    t.beat4(8, 8); t.low(bass, 8, a, ROLL); t.chords(pluck, 8, a, STAB, .5); t.line(musette, 8, tune, 1.2); t.chords(pad, 8, a, HOLD, .7)
    t.beat4(16, 8, hats=False); t.low(bass, 16, a, PUMP); t.chords(organ, 16, a, STAB, .45); t.line(pluck, 16, tune, .9, 12); t.chords(pad, 16, a, HOLD)
    t.beat4(24, 8); t.low(bass, 24, a, ROLL); t.chords(pluck, 24, a, STAB, .5); t.line(musette, 24, tune, 1.0); t.line(lead, 24, tune, .6, -12); t.chords(pad, 24, a, HOLD, .8)
    t.save("fr_2")

def berlin_1():
    t = Track(136, 32); a = ["Am", "F", "C", "G"] * 2
    tune = ["76 - 76 74 72 - 74 -", "72 - 69 - 72 74 - -", "76 - 76 79 76 - 74 -", "74 - 71 - 74 76 - -", "81 - 81 79 76 - 79 -", "77 - 76 - 74 72 - -", "76 - 79 - 84 - 83 -", "79 - 74 - 79 - - -"]
    arp = {"Am": "69 72 76 81 76 72 69 76 72 76 81 84 81 76 72 76", "F": "65 69 72 77 72 69 65 72 69 72 77 81 77 72 69 72", "C": "67 72 76 79 76 72 67 76 72 76 79 84 79 76 72 76", "G": "67 71 74 79 74 71 67 74 71 74 79 83 79 74 71 74"}
    run = [arp[c] for c in a]
    t.beat4(0, 8); t.low(bass, 0, a, ROLL); t.line(pluck, 0, run, .45, 0, 16)
    t.beat4(8, 8); t.low(bass, 8, a, ROLL); t.line(lead, 8, tune); t.chords(pad, 8, a, HOLD, .8)
    t.beat4(16, 8, kicks=False, hats=False); t.chords(pad, 16, a, HOLD, 1.4); t.line(pluck, 16, run, .7, 0, 16); t.line(lead, 16, tune, .5, -12)
    t.beat4(24, 8); t.low(bass, 24, a, ROLL); t.line(lead, 24, tune, 1.0); t.line(pluck, 24, run, .4, 0, 16); t.chords(pad, 24, a, HOLD, .8); t.line(brass, 24, tune, .5, -12)
    t.save("de_1")

def berlin_2():
    t = Track(132, 32); a = ["Dm", "Dm", "Dm", "C", "Dm", "Dm", "Bb", "C"]
    drive = ["38 38 50 38 41 38 50 48 38 38 50 38 36 38 41 43"] * 3 + ["36 36 48 36 40 36 48 46 36 36 48 36 34 36 40 43"] + ["38 38 50 38 41 38 50 48 38 38 50 38 36 38 41 43"] * 2 + ["34 34 46 34 38 34 46 41 34 34 46 34 33 34 38 41", "36 36 48 36 40 36 48 46 36 36 48 36 40 43 48 52"]
    call = ["74 . 74 . . 77 - 74", ". . 72 . 74 - . .", "74 . 74 . . 77 - 79", "79 - 77 - 76 - 72 -", "74 . 74 . . 77 - 74", ". . 81 . 77 - . .", "77 - 74 - 70 - 74 -", "76 - 79 - 84 - . ."]
    t.beat4(0, 8); t.line(acid, 0, drive, .9, 0, 16); t.low(bass, 0, a, PUMP, .7)
    t.beat4(8, 8); t.line(acid, 8, drive, .7, 0, 16); t.low(bass, 8, a, PUMP, .8); t.line(lead, 8, call); t.chords(organ, 8, a, OFF, .35)
    t.beat4(16, 8, hats=False); t.line(acid, 16, drive, .9, 0, 16); t.chords(pad, 16, a, HOLD, 1.3)
    t.beat4(24, 8); t.line(acid, 24, drive, .6, 0, 16); t.low(bass, 24, a, PUMP, .8); t.line(lead, 24, call); t.line(brass, 24, call, .7, -12); t.chords(organ, 24, a, OFF, .35); t.chords(pad, 24, a, HOLD, .7)
    t.save("de_2")

HOLDB = [(0, 3.8, 0)]
if __name__ == "__main__":
    for make in (gent_1, gent_2, france_1, france_2, berlin_1, berlin_2): make()
