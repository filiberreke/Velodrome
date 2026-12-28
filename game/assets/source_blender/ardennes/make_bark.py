"""The real bark of Mies, cut out of Tim's phone recording. Only the barking is used: the talking and the knock before it stay out.
Run: python make_bark.py <recording.m4a>   (needs numpy and ffmpeg). Writes bark.wav (all six barks) and bark_home.wav (the last two)."""
import os, subprocess, sys, wave
import numpy as np
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../ardennes")
RATE = 48000
BARKS = (4.425, 4.915, 5.225, 5.595, 5.985, 6.490)  # Where each one begins in the recording, in seconds.
END = 7.08

raw = subprocess.run(["ffmpeg", "-v", "error", "-i", sys.argv[1], "-ac", "1", "-ar", str(RATE), "-af", "highpass=f=170:poles=2", "-f", "f32le", "-"], capture_output=True, check=True).stdout
sound = np.frombuffer(raw, np.float32).astype(float)

# The first bark is twice as loud as the others: lift those, gently, so none of them drowns in the crowd.
edges = [round(t * RATE) for t in BARKS] + [round(END * RATE)]
peaks = [np.abs(sound[a:b]).max() for a, b in zip(edges, edges[1:])]
gains = [(max(peaks) / p) ** 0.75 for p in peaks]
gain = np.ones(sound.size)
for a, b, g in zip(edges, edges[1:], gains): gain[a - 480:b - 480] = g
smooth = np.hanning(480); gain = np.convolve(gain, smooth / smooth.sum(), "same")  # 10 ms, in the quiet just before a bark.
sound = sound * gain


def save(name, start):
    x = sound[round((start - .012) * RATE):round(END * RATE)].copy()
    x[:240] *= np.linspace(0, 1, 240)
    x[-14400:] *= np.cos(np.linspace(0, np.pi / 2, 14400)) ** 2
    x = np.tanh(x / np.abs(x).max() * 1.5) / np.tanh(1.5) * .95  # Rounder peaks, fuller bark.
    with wave.open(os.path.join(OUT, name), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())
    print(name, "%.2f s" % (x.size / RATE), "peak %.2f" % np.abs(x).max())


save("bark.wav", BARKS[0])
save("bark_home.wav", BARKS[4])
