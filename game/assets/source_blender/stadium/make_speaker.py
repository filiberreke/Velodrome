"""The speaker of each hall: Dutch in Ghent, French in Roubaix, German in Berlin, Dutch or English in the Vélodrome.
All lines are spoken by Tim. One recording per language holds every line of speaker_lines.py in that order, with about two
seconds of silence in between. A line that went wrong is simply said again; the last time counts. This script cuts the
recording, finds out which line is which (speech recognition), and sends every line through the megaphones of the hall.
Run: python make_speaker.py                                       only the list for the game (after a change in speaker_lines.py)
     python make_speaker.py nl <recording> <folder of sherpa-onnx-whisper-small>     all lines of that language
     ONLY=cheer_2 python make_speaker.py nl <recording> <folder>                     one line again, the rest stays as it is
Needs numpy, scipy, soundfile, sherpa-onnx and ffmpeg."""
import json, os, re, subprocess, sys, unicodedata
import numpy as np, soundfile as sf
from scipy.signal import butter, fftconvolve, lfilter, resample_poly, sosfilt
from speaker_lines import LINES

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../stadium/speaker"))
R, H = 22050, 44100 # The voice, and the hall.
LINE_GAP = 1.1 # Seconds of silence that separate two lines; shorter is a breath.
TAIL = 1.2 # What the hall still says after the last word; TAIL_S in stadium_atmosphere.gd.
LOUD_DB = -17.0 # Every line equally loud (K-weighted), VOICE_LOUD_DB in stadium_atmosphere.gd.

def high(f, o=2, r=R): return butter(o, f, "high", fs=r, output="sos")
def low(f, o=2, r=R): return butter(o, f, "low", fs=r, output="sos")
def rms(x): return float(np.sqrt((x ** 2).mean()) + 1e-9)

# --- cutting and recognising ------------------------------------------------------------------------------------------

def read(path, rate=R, channels=1):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", str(channels), "-ar", str(rate), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "f4").reshape(-1, channels).astype(float)

def pieces(x):
    """Everything that is clearly louder than the room, split where it is silent for LINE_GAP."""
    step = R // 100
    e = np.sqrt(np.convolve(sosfilt(high(120), x) ** 2, np.ones(3 * step) / (3 * step), "same"))[::step]
    level = 20 * np.log10(e + 1e-6)
    limit = max(np.percentile(level, 15) + 10, np.percentile(level, 97) - 32)
    found = []
    for i in np.flatnonzero(level > limit):
        if found and i - found[-1][1] < LINE_GAP * 100: found[-1][1] = i
        else: found.append([i, i])
    found = [(a, b) for a, b in found if (level[a:b + 1] > limit).sum() > 22] # No clicks.
    return [(max(0, (a - 6) * step), min(len(x), (b + 14) * step)) for a, b in found]

NUMBERS = {"nl": ("drie", "vijf", "tien"), "en": ("three", "five", "ten"), "fr": ("trois", "cinq", "dix"), "de": ("drei", "fünf", "zehn")} # The recogniser likes digits.

def plain(text): return re.sub(r"[^a-z0-9]", "", unicodedata.normalize("NFKD", text.lower().replace("ß", "ss")).encode("ascii", "ignore").decode())

def errors(want, got):
    a, b = plain(want), plain(got); row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        new = [i]
        for j, y in enumerate(b, 1): new.append(min(row[j] + 1, new[-1] + 1, row[j - 1] + (x != y)))
        row = new
    return row[-1] / max(1, len(a), len(b))

def wrong_by(want, got):
    """"Lap gained! Lap gained!" often comes back as one."""
    once = " ".join(dict.fromkeys(part.strip() for part in re.findall(r"[^.!?]+[.!?]", want)))
    return min(errors(want, got), errors(once, got) + .02)

def match(texts, heard):
    """The cheapest way through: in order, a line may come back, be missing, or be cut in two or three by a long breath.
    Returns per line every attempt as (first piece, last piece, errors)."""
    one = [[wrong_by(text, piece) for piece in heard] for text in texts]
    n, m = len(heard), len(texts); best = {(0, -1): (0.0, None, None)}
    for i in range(n):
        for j in range(-1, m):
            if (i, j) not in best: continue
            cost = best[i, j][0]
            def offer(key, price, what):
                if key not in best or price < best[key][0]: best[key] = (price, (i, j), what)
            offer((i + 1, j), cost + min(.62, .12 + .02 * len(plain(heard[i]))), None) # Something else: a cough, a false start, a word to the dog.
            for k in range(1, min(3, n - i) + 1):
                text = " ".join(heard[i:i + k])
                for to in range(max(j, 0), min(m, j + 8)):
                    wrong = wrong_by(texts[to], text) if k > 1 else one[to][i]
                    if k > 1 and wrong > min(one[to][i:i + k]) - .08: continue # Together has to be better than apart.
                    if wrong < .6: offer((i + k, to), cost + wrong * k ** .5 + .8 * max(0, to - j - 1) + (.12 if to == j else 0) + .02 * (k - 1), (to, i, i + k - 1, wrong))
    key = min((k for k in best if k[0] == n), key=lambda k: best[k][0] + .8 * (m - 1 - k[1])); took = {}
    while key and best[key][1] is not None:
        _, back, what = best[key]
        if what: took.setdefault(what[0], []).insert(0, what[1:])
        key = back
    # Not understood at all, but there it sits, between its neighbours.
    used = {k for tries in took.values() for a, b, _ in tries for k in range(a, b + 1)}
    for j in range(m):
        if j in took: continue
        before = max([took[i][-1][1] for i in took if i < j], default=-1); after = min([took[i][0][0] for i in took if i > j], default=n)
        lost = [i for i in range(m) if i not in took and max([-1] + [q for q in took if q < i]) == max([-1] + [q for q in took if q < j])]
        free = [k for k in range(before + 1, after) if k not in used and len(plain(heard[k])) > 3]
        if len(lost) == 1 and free: took[j] = [(k, k, 1.0) for k in free]
    return took

# --- the megaphones ---------------------------------------------------------------------------------------------------

def peak(x, f, q, gain):
    a = 10 ** (gain / 40); w = 2 * np.pi * f / R; s = np.sin(w) / (2 * q)
    return lfilter(np.array([1 + s * a, -2 * np.cos(w), 1 - s * a]) / (1 + s / a), np.array([1 + s / a, -2 * np.cos(w), 1 - s / a]) / (1 + s / a), x)

def megaphone(x, drive=3.0, bright=3.0, floor=330, top=5000, bark=5.0):
    """A horn that is pushed too far. Highs up first: otherwise the lowest tones of a shout do all the crackling and eat
    the consonants. These are the numbers Tim chose by ear ("sterk")."""
    x = sosfilt(high(floor * .8), x); x = x + bright * sosfilt(high(1300, 1), x)
    env = np.sqrt(np.convolve(x ** 2, np.ones(1800) / 1800, "same")) + 6e-3
    x = x / env ** .25; x /= rms(x)
    x = np.tanh(drive * (x * .45 + .06)) - np.tanh(drive * .06)
    x = sosfilt(low(top), sosfilt(high(floor, 3), x))
    for f, q, gain in ((900, 3.0, bark * .5), (1800, 3.2, bark), (3000, 2.8, bark * .6)): x = peak(x, f, q, gain)
    return x / rms(x)

def hall(x, echo=.6, wet=.12, ring=1.5):
    """Horns all round the track: the nearest first, the others talk after it; then the roof."""
    x = resample_poly(x, 2, 1); n = int(ring * H); y = np.zeros((len(x) + H + n, 2)); rng = np.random.default_rng(3)
    for late, gain, pan, cut in ((0, 1, -.1, 11000), (.031, .40 * echo, .7, 4600), (.058, .30 * echo, -.8, 4000), (.094, .22 * echo, .45, 3400), (.149, .17 * echo, -.5, 3000), (.212, .12 * echo, .9, 2400), (.305, .08 * echo, -.9, 2000)):
        z = sosfilt(low(cut, 1, H), x) * gain; i = int(late * H); angle = (pan + 1) * np.pi / 4
        y[i:i + len(z), 0] += z * np.cos(angle); y[i:i + len(z), 1] += z * np.sin(angle)
    for c in (0, 1):
        ir = sosfilt(low(3600, 1, H), rng.normal(size=n) * 10 ** (-3 * np.arange(n) / n)); ir[:int(.04 * H)] = 0; ir /= np.sqrt((ir ** 2).sum())
        y[:, c] += wet * fftconvolve(y[:, c], ir)[:len(y)]
    return y

def loudness(y, rate=H):
    """As loud as an ear hears it: BS.1770 without the gate, in dB."""
    k = sosfilt(high(38, 2, rate), y, axis=0); k = k + .585 * sosfilt(high(1500, 2, rate), k, axis=0)
    return 10 * np.log10(sum((k[:, c] ** 2).mean() for c in range(k.shape[1])) + 1e-12)

def speak(x):
    """One line, from the raw recording to what hangs in the hall."""
    x = x.copy(); f = R // 60; x[:f] *= np.linspace(0, 1, f); x[-3 * f:] *= np.linspace(1, 0, 3 * f)
    x /= rms(x) / .1; n = len(x) * 2
    y = hall(megaphone(x))[:n + int(TAIL * H)]
    y *= 10 ** ((LOUD_DB - loudness(y[:n])) / 20)
    y[-H // 2:] *= np.linspace(1, 0, H // 2)[:, None] ** 2
    over = abs(y) > .7; y[over] = np.sign(y[over]) * (.7 + .28 * np.tanh((abs(y[over]) - .7) / .28)) # No sharp corners.
    return y

# --- the list for the game, and everything together -------------------------------------------------------------------

def book(lang): return [(f"{moment}_{k + 1}", *((text, "") if isinstance(text, str) else text)) for moment, texts in LINES[lang].items() for k, text in enumerate(texts)]

def write_book():
    """The same list for the game: game/stadium_speaker.gd."""
    rows = ["extends RefCounted", "## Every line of the speakers, per language and moment. Written by source_blender/stadium/make_speaker.py from speaker_lines.py:",
        "## change the text there. file = recording in assets/stadium/speaker/<language>/; venue = only in that stadium.", "const BOOK := {"]
    for lang, lines in LINES.items():
        rows.append(f'\t"{lang}": {{')
        for moment in lines:
            items = [item for item in book(lang) if item[0].rsplit("_", 1)[0] == moment]
            rows.append(f'\t\t"{moment}": [' + ", ".join(f'{{"file": "{file}", "venue": "{venue}", "text": {json.dumps(text, ensure_ascii=False)}}}' for file, text, venue in items) + "],")
        rows.append("\t},")
    open(os.path.join(OUT, "../../../stadium_speaker.gd"), "w", encoding="utf-8", newline="\n").write("\n".join(rows) + "\n}\n")

def main():
    write_book()
    if len(sys.argv) < 4: return # Only the list.
    import sherpa_onnx
    lang, recording, ears = sys.argv[1:4]
    ear = sherpa_onnx.OfflineRecognizer.from_whisper(encoder=f"{ears}/small-encoder.int8.onnx", decoder=f"{ears}/small-decoder.int8.onnx", tokens=f"{ears}/small-tokens.txt", language=lang, task="transcribe", num_threads=2)
    def hear(x):
        s = ear.create_stream(); s.accept_waveform(16000, np.concatenate([np.zeros(4000), resample_poly(x, 320, 441), np.zeros(8000)]).astype("float32")); ear.decode_stream(s); return s.result.text.strip()
    x = read(recording)[:, 0]; parts = pieces(x); heard = [hear(x[a:b] / max(1e-3, abs(x[a:b]).max()) * .8) for a, b in parts]
    heard = [re.sub(r"\b(3|5|10)\b", lambda d: NUMBERS[lang][("3", "5", "10").index(d[1])], text) for text in heard]
    lines = book(lang); took = match([text for _, text, _ in lines], heard); os.makedirs(f"{OUT}/{lang}", exist_ok=True)
    print(f"{len(parts)} pieces, {len(took)} of {len(lines)} lines found")
    for j, (file, text, _) in enumerate(lines):
        if os.environ.get("ONLY", file) != file: continue
        if j not in took: print(f"MISSING {file}: {text}"); continue
        # The last time counts, unless it broke off halfway.
        tries = took[j]; first, last, wrong = next((t for t in reversed(tries) if t[2] < min(u[2] for u in tries) + .3))
        y = speak(x[parts[first][0]:parts[last][1]])
        sf.write(f"/tmp/_line_{lang}.wav", y, H)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", f"/tmp/_line_{lang}.wav", "-c:a", "libvorbis", "-q:a", "4", f"{OUT}/{lang}/{file}.ogg"], check=True)
        print(f"{'CHECK ' if wrong > .35 else ''}{file:14s} {parts[first][0] / R:6.1f} s, {len(tries)}x, {wrong:.2f}  {text}  ->  {' '.join(heard[first:last + 1])}", flush=True)
    used = {k for tries in took.values() for a, b, _ in tries for k in range(a, b + 1)}
    for k, text in enumerate(heard):
        if k not in used: print(f"NOT USED {parts[k][0] / R:.1f} s: {text}")

if __name__ == "__main__": main()
