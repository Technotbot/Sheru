"""Police siren loop (audio/sfx/siren.ogg): an original two-tone wail, made
from scratch. Loops seamlessly; the game adds Doppler and distance.
Usage: python3 art_src/siren_gen.py"""
import os, subprocess, tempfile
import numpy as np, soundfile as sf
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SR = 32000
T = 3.2  # two hi-lo cycles
t = np.arange(int(SR * T)) / SR
# smooth wail between 620 and 1180 Hz, period 1.6 s
f = 900 + 280 * np.sin(2 * np.pi * t / 1.6 - np.pi / 2)
ph = 2 * np.pi * np.cumsum(f) / SR
x = 0.55 * np.sign(np.sin(ph)) * 0.35 + 0.5 * np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.08 * np.sin(3 * ph)
# horn-speaker band
from scipy.signal import butter, lfilter
b, a = butter(2, [450 / (SR / 2), 3800 / (SR / 2)], btype="band")
x = lfilter(b, a, x)
x = x / np.abs(x).max() * 0.8
with tempfile.TemporaryDirectory() as td:
    w = os.path.join(td, "s.wav"); sf.write(w, x.astype(np.float32), SR)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "4",
                    os.path.join(ROOT, "audio/sfx/siren.ogg")], check=True)
print("siren.ogg", T, "s")
