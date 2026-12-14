"""Small DSP kit for the original soundtrack: oscillators, plucked strings,
drums, filters, reverb and mixing. Everything is synthesized; no samples."""
import numpy as np
from scipy.signal import lfilter, fftconvolve, butter, sosfilt

SR = 32000
rng = np.random.default_rng(4747)


def secs(n):
    return int(round(n * SR))


def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


# ------------------------------------------------------------------ filters
def lp(x, fc, order=2):
    fc = min(max(fc, 20.0), SR * 0.45)
    return sosfilt(butter(order, fc, "low", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    fc = min(max(fc, 10.0), SR * 0.45)
    return sosfilt(butter(order, fc, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [max(lo, 20), min(hi, SR * 0.45)], "band", fs=SR, output="sos"), x)


def peak(x, f0, gain_db, q=1.0):
    A = 10 ** (gain_db / 40)
    w = 2 * np.pi * f0 / SR
    al = np.sin(w) / (2 * q)
    b = [1 + al * A, -2 * np.cos(w), 1 - al * A]
    a = [1 + al / A, -2 * np.cos(w), 1 - al / A]
    return lfilter(np.array(b) / a[0], np.array(a) / a[0], x)


def sweep_lp(x, f_start, f_end):
    """time-varying one-pole-ish low-pass via block processing"""
    out = np.zeros_like(x)
    n = len(x)
    blk = 256
    zi = None
    fs = np.geomspace(max(f_start, 30), max(f_end, 30), max(1, n // blk + 1))
    for i in range(0, n, blk):
        f = fs[i // blk]
        sos = butter(2, min(f, SR * 0.45), "low", fs=SR, output="sos")
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        out[i:i + blk], zi = sosfilt(sos, x[i:i + blk], zi=zi)
    return out


# ------------------------------------------------------------------ envelopes
def adsr(n, a=0.01, d=0.1, s=0.7, r=0.1):
    e = np.ones(n) * s
    na, nd, nr = secs(a), secs(d), secs(r)
    na = min(na, n)
    e[:na] = np.linspace(0, 1, na, endpoint=False) if na else e[:na]
    nd2 = min(nd, max(0, n - na))
    if nd2:
        e[na:na + nd2] = np.linspace(1, s, nd2)
    nr = min(nr, n)
    if nr:
        e[n - nr:] *= np.linspace(1, 0, nr)
    return e


def decay(n, t60):
    t = np.arange(n) / SR
    return np.exp(-6.9 * t / max(t60, 1e-3))


# ------------------------------------------------------------------ oscillators
def phase_of(freq, n):
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,)) if np.ndim(freq) else np.full(n, float(freq))
    return 2 * np.pi * np.cumsum(f) / SR


def additive(freq, n, amps, phase=None, inharm=0.0):
    ph = phase_of(freq, n) if phase is None else phase
    f0 = float(np.max(freq)) if np.ndim(freq) else float(freq)
    out = np.zeros(n)
    for k, a in enumerate(amps, start=1):
        if a == 0:
            continue
        kk = k * (1 + inharm * k * k)
        if f0 * kk > SR * 0.45:
            break
        out += a * np.sin(ph * kk)
    return out


def saw(freq, n, nharm=40, bright=1.0):
    return additive(freq, n, [(1.0 / k) * (bright ** (k - 1)) for k in range(1, nharm + 1)])


def square(freq, n, nharm=30):
    return additive(freq, n, [(1.0 / k if k % 2 else 0.0) for k in range(1, nharm + 1)])


def vibrato(freq, n, rate=5.5, depth=0.012, delay=0.15):
    t = np.arange(n) / SR
    ramp = np.clip((t - delay) / 0.3, 0, 1)
    return freq * (1 + depth * ramp * np.sin(2 * np.pi * rate * t))


def glide(f_from, f_to, n, t=0.08):
    k = np.clip(np.arange(n) / max(secs(t), 1), 0, 1)
    k = k * k * (3 - 2 * k)
    return f_from * (f_to / f_from) ** k


def noise(n):
    return rng.uniform(-1, 1, n)


# ------------------------------------------------------------------ plucked strings
def ks(freq, dur, bright=0.6, damp=0.996, pick=0.5):
    """Karplus-Strong string via an IIR comb (fast)."""
    n = secs(dur)
    N = max(2, int(round(SR / freq - 0.5)))
    exc = noise(N)
    exc = lp(exc, 800 + 7000 * bright)
    # pick position comb
    d = max(1, int(N * pick * 0.5))
    exc = exc - np.concatenate([np.zeros(d), exc[:-d]])
    x = np.zeros(n)
    x[:N] = exc[:min(N, n)]
    a = np.zeros(N + 2)
    a[0] = 1.0
    a[N] = -0.5 * damp
    a[N + 1] = -0.5 * damp
    y = lfilter([1.0], a, x)
    return y / (np.max(np.abs(y)) + 1e-9)


def sitar(freq, dur, bend_to=None, bend_at=0.3):
    """Bright buzzing pluck (jawari): additive partials with a moving spectral
    peak, sympathetic shimmer, optional meend (slide) to another pitch."""
    n = secs(dur)
    f = np.full(n, float(freq))
    if bend_to:
        s0 = secs(bend_at)
        f[s0:] = glide(freq, bend_to, n - s0, 0.18)
    t = np.arange(n) / SR
    ph = phase_of(f, n)
    out = np.zeros(n)
    for k in range(1, 28):
        if freq * k > SR * 0.42:
            break
        # jawari: a formant-like peak sweeping down the harmonics as the note decays
        centre = 14 * np.exp(-t * 2.2) + 3
        amp = (1.0 / k ** 0.6) * (0.35 + 0.65 * np.exp(-((k - centre) ** 2) / 18.0))
        out += amp * np.exp(-t * (1.2 + 0.25 * k)) * np.sin(ph * k + 0.3 * k)
    out *= adsr(n, 0.002, 0.05, 1.0, 0.05)
    out += 0.15 * ks(freq * 2, dur, 0.9, 0.998) * decay(n, dur)
    return out * 0.5


def tumbi(freq, dur):
    return ks(freq, dur, 0.95, 0.993, 0.2) * decay(secs(dur), dur * 0.8)


def mandolin(freq, dur):
    n = secs(dur)
    a = ks(freq, dur, 0.85, 0.995, 0.3)
    b = ks(freq * 1.003, dur, 0.85, 0.995, 0.35)
    return (a + b) * 0.5 * decay(n, dur)


def guitar(freq, dur, bright=0.5):
    return ks(freq, dur, bright, 0.997, 0.4) * decay(secs(dur), dur * 1.2)


# ------------------------------------------------------------------ winds and reeds
def bansuri(freq, dur, f_from=None):
    n = secs(dur)
    f = glide(f_from, freq, n, 0.09) if f_from else np.full(n, float(freq))
    f = vibrato(f, n, 5.2, 0.010, 0.25)
    ph = phase_of(f, n)
    tone = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.07 * np.sin(3 * ph)
    breath = bp(noise(n), freq * 0.8, freq * 3.5) * 0.12
    return (tone + breath) * adsr(n, 0.06, 0.1, 0.85, min(0.15, dur * 0.4)) * 0.6


def shehnai(freq, dur, f_from=None):
    n = secs(dur)
    f = glide(f_from, freq, n, 0.06) if f_from else np.full(n, float(freq))
    f = vibrato(f, n, 6.5, 0.014, 0.12)
    x = additive(f, n, [1, 0.9, 0.85, 0.7, 0.6, 0.45, 0.35, 0.25, 0.18, 0.12, 0.08])
    x = peak(x, 1300, 9, 1.5)
    x = peak(x, 2600, 5, 2.0)
    return np.tanh(x * 0.6) * adsr(n, 0.03, 0.05, 0.9, min(0.08, dur * 0.3)) * 0.45


def harmonium(freq, dur):
    n = secs(dur)
    a = additive(freq, n, [1.0 / k for k in range(1, 14)])
    b = additive(freq * 1.004, n, [0.8 / k for k in range(1, 14)])
    x = lp(a + b, 3500)
    return x * adsr(n, 0.08, 0.1, 0.9, 0.12) * 0.25


def brass(freq, dur, stab=False):
    n = secs(dur)
    x = saw(vibrato(np.full(n, float(freq)), n, 5.0, 0.004, 0.2), n, 30)
    fc0, fc1 = (500, 4000) if stab else (700, 2600)
    x = sweep_lp(x, fc1, fc0) if stab else sweep_lp(x, fc0, fc1)
    env = adsr(n, 0.01 if stab else 0.06, 0.15, 0.6 if stab else 0.85, 0.08)
    return np.tanh(x * 1.2) * env * 0.35


def strings(freq, dur, attack=0.25):
    n = secs(dur)
    out = np.zeros(n)
    for det in (-0.006, -0.002, 0.003, 0.007):
        out += saw(vibrato(np.full(n, freq * (1 + det)), n, 5.0 + det * 100, 0.003, 0.3), n, 24, 0.97)
    out = lp(out, min(4500, freq * 10))
    return out * adsr(n, attack, 0.2, 0.85, min(0.35, dur * 0.4)) * 0.12


def choir(freq, dur, vowel="aa"):
    n = secs(dur)
    out = np.zeros(n)
    for det in (-0.005, 0.0, 0.006):
        out += saw(vibrato(np.full(n, freq * (1 + det)), n, 5.3, 0.006, 0.2), n, 30)
    F = {"aa": (800, 1150, 2900), "oo": (400, 800, 2600), "ee": (300, 2300, 3000)}[vowel]
    y = sum(bp(out, f * 0.85, f * 1.15) * g for f, g in zip(F, (1.0, 0.6, 0.25)))
    return y * adsr(n, 0.3, 0.2, 0.9, 0.4) * 0.25


def pad(freq, dur):
    n = secs(dur)
    out = sum(saw(np.full(n, freq * (1 + d)), n, 16, 0.95) for d in (-0.008, 0, 0.009))
    return lp(out, 1800) * adsr(n, 0.6, 0.3, 0.8, 0.8) * 0.08


def epiano(freq, dur):
    """FM electric piano with tremolo (lofi keys)"""
    n = secs(dur)
    t = np.arange(n) / SR
    idx = 1.8 * np.exp(-t * 3.0) + 0.3
    mod = np.sin(2 * np.pi * freq * t) * idx
    x = np.sin(2 * np.pi * freq * t + mod) + 0.25 * np.sin(2 * np.pi * freq * 2 * t) * np.exp(-t * 6)
    x *= 1 + 0.12 * np.sin(2 * np.pi * 4.5 * t)
    return x * decay(n, max(dur, 1.2)) * adsr(n, 0.004, 0.1, 1.0, 0.08) * 0.3


def pluck_synth(freq, dur):
    n = secs(dur)
    x = saw(np.full(n, float(freq)), n, 24)
    x = sweep_lp(x, 5000, 600) * decay(n, 0.5)
    return x * 0.35


def bass(freq, dur, kind="sub"):
    n = secs(dur)
    t = np.arange(n) / SR
    if kind == "808":
        f = freq * (1 + 1.2 * np.exp(-t * 30))
        x = np.tanh(np.sin(phase_of(f, n)) * 1.6) * decay(n, max(dur, 0.6))
        return x * 0.6
    if kind == "pluck":
        x = lp(saw(np.full(n, float(freq)), n, 20), 900) * decay(n, 0.6)
        return x * 0.6
    x = np.sin(phase_of(freq, n)) + 0.3 * lp(saw(np.full(n, float(freq)), n, 12), 400)
    return x * adsr(n, 0.005, 0.1, 0.8, 0.05) * 0.5


# ------------------------------------------------------------------ drums
def kick(dur=0.45, f0=55, punch=1.0):
    n = secs(dur)
    t = np.arange(n) / SR
    f = f0 * (1 + 3.0 * np.exp(-t * 35))
    x = np.sin(phase_of(f, n)) * decay(n, dur)
    click = hp(noise(n), 2000) * decay(n, 0.01) * 0.3 * punch
    return np.tanh((x + click) * 1.5) * 0.9


def snare(dur=0.25, tone=190):
    n = secs(dur)
    t = np.arange(n) / SR
    body = np.sin(phase_of(tone * (1 + 0.5 * np.exp(-t * 40)), n)) * decay(n, 0.12)
    sn = bp(noise(n), 1500, 9000) * decay(n, 0.2)
    return (body * 0.6 + sn * 0.7) * 0.7


def clap(dur=0.3):
    n = secs(dur)
    x = np.zeros(n)
    for k, off in enumerate((0, 0.011, 0.022, 0.034)):
        s0 = secs(off)
        m = n - s0
        x[s0:] += bp(noise(m), 900, 5000) * decay(m, 0.02 if k < 3 else 0.18)
    return x * 0.5


def hat(dur=0.06, open_=False):
    n = secs(dur if not open_ else 0.35)
    t = np.arange(n) / SR
    metal = sum(np.sign(np.sin(2 * np.pi * f * t)) for f in (3200, 4870, 6300, 8100, 9500))
    x = hp(metal * 0.2 + noise(n), 7000) * decay(n, 0.05 if not open_ else 0.3)
    return x * 0.25


def shaker(dur=0.08):
    n = secs(dur)
    return bp(noise(n), 5000, 12000) * adsr(n, 0.015, 0.02, 0.6, 0.04) * 0.2


def dhol(kind="dagga"):
    """dagga = big bass side, tilli = sharp treble stick, both = together"""
    if kind == "tilli":
        n = secs(0.18)
        t = np.arange(n) / SR
        ring = np.sin(phase_of(420 * (1 + 0.2 * np.exp(-t * 60)), n)) * decay(n, 0.09)
        crack = bp(noise(n), 1800, 6000) * decay(n, 0.03)
        return (ring * 0.5 + crack) * 0.55
    n = secs(0.6)
    t = np.arange(n) / SR
    f = 78 * (1 + 0.9 * np.exp(-t * 18))
    x = np.sin(phase_of(f, n)) * decay(n, 0.45) + 0.4 * np.sin(phase_of(f * 1.6, n)) * decay(n, 0.15)
    slap = lp(noise(n), 900) * decay(n, 0.04) * 0.6
    out = np.tanh((x + slap) * 1.4) * 0.75
    if kind == "both":
        tl = dhol("tilli")
        out[:len(tl)] += tl
    return out


def tabla(bol="na", pitch=1.0):
    """bols: na/ta (ringing dayan), tin (soft), tun, ge (open bayan, pitch rises),
    ke/ka (dry slap), dha = na+ge, dhin = tin+ge"""
    if bol == "dha":
        a, b = tabla("na", pitch), tabla("ge", pitch)
        n = max(len(a), len(b))
        return np.pad(a, (0, n - len(a))) + np.pad(b, (0, n - len(b)))
    if bol == "dhin":
        a, b = tabla("tin", pitch), tabla("ge", pitch)
        n = max(len(a), len(b))
        return np.pad(a, (0, n - len(a))) + np.pad(b, (0, n - len(b)))
    if bol in ("ke", "ka"):
        n = secs(0.09)
        return lp(noise(n), 1200) * decay(n, 0.04) * 0.5
    if bol == "ge":
        n = secs(0.7)
        t = np.arange(n) / SR
        f = 95 * pitch * (1 + 0.35 * (1 - np.exp(-t * 8)))
        return np.sin(phase_of(f, n)) * decay(n, 0.6) * 0.7
    f0 = 520 * pitch * (1.0 if bol in ("na", "ta") else 0.92)
    n = secs(0.5 if bol != "tin" else 0.35)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for k, a in zip((1, 2, 3, 4, 5), (1, 0.6, 0.45, 0.25, 0.12)):
        x += a * np.sin(2 * np.pi * f0 * k * t) * np.exp(-t * (6 + k * 3))
    x += bp(noise(n), 2000, 6000) * decay(n, 0.01) * 0.4
    return x * (0.45 if bol != "tin" else 0.3)


def dholak(kind="bass"):
    if kind == "bass":
        n = secs(0.4)
        t = np.arange(n) / SR
        return np.sin(phase_of(110 * (1 + 0.5 * np.exp(-t * 25)), n)) * decay(n, 0.3) * 0.6
    n = secs(0.12)
    return bp(noise(n), 800, 4000) * decay(n, 0.05) * 0.5 + tabla("na", 0.8)[:n] * 0.3


def manjira(dur=0.6):
    n = secs(dur)
    t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, d in ((2950, 4), (5320, 6), (7910, 8), (10200, 10)))
    return x * 0.06


def timpani(freq=65, dur=1.4):
    n = secs(dur)
    t = np.arange(n) / SR
    x = sum(a * np.sin(2 * np.pi * freq * r * t) * np.exp(-t * d) for r, a, d in ((1, 1, 2.5), (1.5, 0.5, 4), (1.98, 0.3, 5)))
    x += lp(noise(n), 600) * decay(n, 0.08) * 0.5
    return x * 0.5


def boom(dur=3.0):
    """cinematic impact: sub drop + noise burst"""
    n = secs(dur)
    t = np.arange(n) / SR
    f = 40 * (1 + 2 * np.exp(-t * 6))
    x = np.sin(phase_of(f, n)) * decay(n, dur) + lp(noise(n), 300) * decay(n, 0.6) * 0.6
    return np.tanh(x * 1.5) * 0.9


def riser(dur=2.0):
    n = secs(dur)
    t = np.arange(n) / SR
    x = noise(n)
    out = np.zeros(n)
    blk = 512
    for i in range(0, n, blk):
        f = 400 + 9000 * (i / n) ** 2
        out[i:i + blk] = bp(x[i:i + blk + 64], f * 0.8, f * 1.25)[:len(out[i:i + blk])]
    return out * (t / dur) ** 2 * 0.4


def vinyl(n):
    crack = (rng.random(n) > 0.9993) * rng.uniform(-1, 1, n)
    hiss = lp(noise(n), 5000) * 0.02
    return lp(crack, 3000) * 0.5 + hiss


# ------------------------------------------------------------------ space and mix
_IR = {}


def reverb(x, size=1.8, mix=0.25, bright=6000, pre=0.012):
    """stereo convolution reverb: returns (L, R)"""
    key = (size, bright)
    if key not in _IR:
        n = secs(size)
        t = np.arange(n) / SR
        irs = []
        for _ in range(2):
            ir = noise(n) * np.exp(-6.9 * t / size)
            ir = lp(ir, bright)
            ir[:secs(pre)] = 0
            irs.append(ir / np.sqrt(np.sum(ir ** 2)))
        _IR[key] = irs
    L = fftconvolve(x, _IR[key][0])[:len(x)]
    R = fftconvolve(x, _IR[key][1])[:len(x)]
    return x * (1 - mix) + L * mix, x * (1 - mix) + R * mix


def pan(x, p):
    """p in [-1, 1] -> (L, R) constant power"""
    a = (p + 1) * np.pi / 4
    return x * np.cos(a), x * np.sin(a)


def compress(x, thresh=0.5, ratio=4.0, att=0.005, rel=0.12):
    env = np.abs(x)
    a1, r1 = np.exp(-1 / (att * SR)), np.exp(-1 / (rel * SR))
    # fast envelope via lfilter (release-dominant approximation)
    e = lfilter([1 - r1], [1, -r1], env)
    g = np.ones_like(x)
    over = e > thresh
    g[over] = (thresh + (e[over] - thresh) / ratio) / e[over]
    return x * g


def master(L, R, target_rms=0.16):
    L, R = compress(L, 0.55, 3.0), compress(R, 0.55, 3.0)
    rms = np.sqrt((np.mean(L ** 2) + np.mean(R ** 2)) / 2) + 1e-9
    k = target_rms / rms
    L, R = np.tanh(L * k * 1.1) / 1.1, np.tanh(R * k * 1.1) / 1.1
    pk = max(np.max(np.abs(L)), np.max(np.abs(R)))
    if pk > 0.97:
        L, R = L * 0.97 / pk, R * 0.97 / pk
    return L, R
