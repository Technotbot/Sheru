"""Synthesizes every sound effect, ambience loop and voice syllable from scratch
(no samples, no third-party audio), so all game audio is original.

Run:  python3 art_src/sfx_gen.py <project dir>
Writes audio/sfx/<name>.ogg, audio/amb/<name>.ogg (seamless loops) and
audio/voice_syl/<timbre>_<vowel>.ogg. Needs numpy and ffmpeg (libvorbis).
"""
import os, subprocess, sys, wave
import numpy as np

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
SR = 22050
rng = np.random.default_rng(47)
TMP = "/tmp/sfx_wav"
os.makedirs(TMP, exist_ok=True)


# ------------------------------------------------------------------ building blocks
def t_(d):
    return np.arange(int(SR * d)) / SR


def noise(d):
    return rng.uniform(-1, 1, int(SR * d))


def env(n, a=0.005, d=0.2, curve=4.0):
    """attack then exponential-ish decay over n samples"""
    t = np.arange(n) / SR
    e = np.minimum(t / max(a, 1e-4), 1.0) * np.exp(-np.maximum(t - a, 0) * curve / max(d, 1e-3))
    return e


def onepole_lp(x, fc):
    a = np.exp(-2 * np.pi * np.asarray(fc, dtype=float) / SR)
    y = np.zeros_like(x)
    prev = 0.0
    if np.ndim(a) == 0:
        b = 1 - a
        for i in range(len(x)):
            prev = b * x[i] + a * prev
            y[i] = prev
    else:
        for i in range(len(x)):
            prev = (1 - a[i]) * x[i] + a[i] * prev
            y[i] = prev
    return y


def hp(x, fc):
    return x - onepole_lp(x, fc)


def biquad_bp(x, f0, q):
    w = 2 * np.pi * f0 / SR
    alpha = np.sin(w) / (2 * q)
    b0, b1, b2 = alpha, 0.0, -alpha
    a0, a1, a2 = 1 + alpha, -2 * np.cos(w), 1 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i in range(len(x)):
        xi = x[i]
        yi = b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, xi, y1, yi
        y[i] = yi
    return y


def sine(f, d, ph=0.0):
    f = np.broadcast_to(np.asarray(f, dtype=float), (int(SR * d),))
    return np.sin(2 * np.pi * np.cumsum(f) / SR + ph)


def saw(f, d):
    f = np.broadcast_to(np.asarray(f, dtype=float), (int(SR * d),))
    p = np.cumsum(f) / SR
    return 2 * (p - np.floor(p + 0.5))


def square(f, d, duty=0.5):
    f = np.broadcast_to(np.asarray(f, dtype=float), (int(SR * d),))
    p = np.cumsum(f) / SR
    return np.where((p % 1.0) < duty, 1.0, -1.0)


def pad(x, d):
    n = int(SR * d)
    return np.concatenate([x, np.zeros(max(0, n - len(x)))])[:n] if n > len(x) else x


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def at(x, delay, total=None):
    z = np.zeros(int(SR * delay))
    y = np.concatenate([z, x])
    return y if total is None else pad(y, total)


def reverb(x, room=0.35, decay=1.2):
    """cheap feedback-comb room, keeps sounds from feeling dry"""
    out = np.copy(x)
    for dl, g in ((0.0297, 0.7), (0.0371, 0.66), (0.0411, 0.62), (0.0437, 0.6)):
        n = int(SR * dl)
        y = np.concatenate([x, np.zeros(int(SR * decay))])
        for i in range(n, len(y)):
            y[i] += g * y[i - n] * 0.92
        out = mix(out, y * room * 0.25)
    return out


def loopify(x, fade=0.4):
    """crossfade the tail into the head so the loop has no click"""
    n = int(SR * fade)
    head = x[:n].copy()
    tail = x[-n:].copy()
    w = np.linspace(0, 1, n)
    body = x[n:-n] if len(x) > 2 * n else x
    seam = tail * (1 - w) + head * w
    return np.concatenate([seam, body[:-0] if False else body])


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def save(folder, name, x, peak=0.89):
    x = norm(np.asarray(x, dtype=float), peak)
    wav = os.path.join(TMP, name + ".wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    out_dir = os.path.join(ROOT, "audio", folder)
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "3", out], check=True)
    print("SFX", folder, name, "%.2fs" % (len(x) / SR))


# ------------------------------------------------------------------ one-shots
def punch(heavy):
    d = 0.35 if heavy else 0.22
    body = sine(np.linspace(140 if heavy else 190, 45, int(SR * d)), d) * env(int(SR * d), 0.002, 0.12 if heavy else 0.07)
    smack = onepole_lp(noise(d), 2500) * env(int(SR * d), 0.001, 0.03)
    snap = hp(noise(0.03), 3000) * env(int(SR * 0.03), 0.0005, 0.01) * 0.6
    return mix(body * (1.2 if heavy else 0.9), smack, snap)


def whoosh(d=0.35, up=True):
    n = noise(d)
    fc = np.linspace(400, 2600, len(n)) if up else np.linspace(2600, 400, len(n))
    w = onepole_lp(n, fc) - onepole_lp(n, fc * 0.25)
    return w * np.sin(np.linspace(0, np.pi, len(n))) ** 1.5


def footstep(k):
    d = 0.12
    thump = sine(np.linspace(120 + 15 * k, 60, int(SR * d)), d) * env(int(SR * d), 0.002, 0.03)
    scuff = onepole_lp(hp(noise(d), 600), 3500 - 400 * k) * env(int(SR * d), 0.003, 0.04) * 0.7
    return mix(thump, scuff)


def step_surface(kind, k):
    """Footstep per surface: wood = hollow knock, carpet = soft muffled thud,
    wet = slap plus a short spray of droplets."""
    d = 0.16
    n = int(SR * d)
    if kind == "wood":
        knock = biquad_bp(noise(d), 260 + 40 * k, 6) * env(n, 0.001, 0.05) * 2.2
        tone = sine(np.linspace(190 + 20 * k, 150, n), d) * env(n, 0.002, 0.07) * 0.6
        return mix(knock, tone, footstep(k) * 0.35)
    if kind == "carpet":
        return onepole_lp(pad(footstep(k), d), 700) * 1.8
    # wet
    slap = onepole_lp(hp(noise(d), 900), 5000) * env(n, 0.001, 0.035) * 0.9
    drops = np.zeros(n)
    for _ in range(7):
        f = rng.uniform(1800, 4200)
        drops = mix(drops, at(sine(f, 0.03) * env(int(SR * 0.03), 0.0005, 0.01) * rng.uniform(0.05, 0.18), rng.uniform(0.01, 0.1), d))
    return mix(pad(footstep(k), d) * 0.7, slap, drops)


def thud_wood():
    """Wooden crate knocked over: hollow knock plus a short rattle."""
    d = 0.45
    knock = biquad_bp(noise(0.2), 220, 4) * env(int(SR * 0.2), 0.001, 0.07) * 3.0
    body = sine(np.linspace(140, 90, int(SR * 0.2)), 0.2) * env(int(SR * 0.2), 0.002, 0.08)
    rattle = mix(*[at(biquad_bp(noise(0.05), rng.uniform(400, 900), 6) * env(int(SR * 0.05), 0.001, 0.02) * 0.8, rng.uniform(0.05, 0.25)) for _ in range(4)])
    return pad(mix(knock, body, rattle), d)


def clang_bin():
    """Municipal plastic/metal dustbin hit: dull boom with a ringing rim."""
    d = 0.8
    boom = sine(np.linspace(110, 70, int(SR * 0.4)), 0.4) * env(int(SR * 0.4), 0.001, 0.14) * 1.2
    ring = mix(*[sine(f, d) * env(int(SR * d), 0.001, 0.22) * a for f, a in ((620, 0.25), (1310, 0.15), (2270, 0.08))])
    hit = hp(noise(0.03), 1500) * env(int(SR * 0.03), 0.0005, 0.01) * 0.6
    return mix(hit, boom, ring)


def thud_box():
    """Cardboard box / plastic stool / cone: soft thump."""
    d = 0.3
    return pad(onepole_lp(noise(0.15), 900) * env(int(SR * 0.15), 0.001, 0.05) * 1.6 + sine(np.linspace(160, 90, int(SR * 0.15)), 0.15) * env(int(SR * 0.15), 0.001, 0.05) * 0.5, d)


def body_fall():
    """A body hitting the ground: heavy low thump, cloth slap, a little grit."""
    d = 0.6
    thump = sine(np.linspace(90, 45, int(SR * 0.3)), 0.3) * env(int(SR * 0.3), 0.002, 0.1) * 1.6
    slap = onepole_lp(noise(0.12), 2200) * env(int(SR * 0.12), 0.001, 0.04) * 0.9
    grit = hp(noise(0.25), 3000) * env(int(SR * 0.25), 0.01, 0.08) * 0.15
    return pad(mix(thump, slap, at(grit, 0.03)), d)


def camera_click():
    """Phone camera shutter: two quick mechanical-ish clicks."""
    c = lambda: hp(noise(0.012), 2500) * env(int(SR * 0.012), 0.0003, 0.004)
    return pad(mix(c(), at(c() * 0.8, 0.07)), 0.15)


def car_door():
    """Car door: latch click then a heavy thunk with a body resonance."""
    d = 0.5
    thunk = sine(np.linspace(95, 55, int(SR * 0.25)), 0.25) * env(int(SR * 0.25), 0.001, 0.07) * 1.3
    body = onepole_lp(noise(0.25), 900) * env(int(SR * 0.25), 0.001, 0.05)
    latch = hp(noise(0.015), 3000) * env(int(SR * 0.015), 0.0003, 0.005) * 0.5
    return pad(mix(latch, at(mix(thunk, body), 0.02)), d)


def shop_bell():
    """Small brass shop-door bell: two bright partial-rich strikes."""
    d = 1.2
    def strike():
        return mix(*[sine(f, d) * env(int(SR * d), 0.001, dec) * a for f, dec, a in
                     ((2093, 0.5, 0.5), (3140, 0.3, 0.3), (5230, 0.15, 0.15), (2110, 0.6, 0.3))])
    return mix(strike(), at(strike() * 0.7, 0.13, d))


def gavel():
    out = np.zeros(int(SR * 1.2))
    for i, dl in enumerate((0.0, 0.32)):
        d = 0.25
        knock = mix(sine(820, d) * env(int(SR * d), 0.0005, 0.05) * 0.6, sine(1290, d) * env(int(SR * d), 0.0005, 0.03) * 0.4,
                    sine(np.linspace(220, 150, int(SR * d)), d) * env(int(SR * d), 0.001, 0.06), hp(noise(0.02), 2000) * 0.5)
        out = mix(out, at(knock, dl))
    return reverb(out, 0.6, 0.8)


def cash():
    d = 1.1
    clunk = mix(sine(np.linspace(300, 90, int(SR * 0.15)), 0.15) * env(int(SR * 0.15), 0.001, 0.05), onepole_lp(noise(0.08), 1800) * 0.5)
    bell = np.zeros(int(SR * d))
    for f, a in ((2093, 1.0), (2637, 0.6), (3136, 0.5), (4186, 0.3)):
        bell += sine(f, d) * a * env(int(SR * d), 0.002, 0.5)
    return mix(clunk, at(bell * 0.5, 0.12))


def coin():
    return mix(at(sine(1568, 0.12) * env(int(SR * 0.12), 0.001, 0.06), 0), at(sine(2093, 0.3) * env(int(SR * 0.3), 0.001, 0.15), 0.07))


def ui_click():
    return mix(sine(1800, 0.04) * env(int(SR * 0.04), 0.0005, 0.01), hp(noise(0.01), 4000) * 0.3)


def ui_back():
    return sine(np.linspace(900, 500, int(SR * 0.08)), 0.08) * env(int(SR * 0.08), 0.001, 0.03)


def horn(f1=415, f2=520, d=0.55):
    tone = mix(square(f1, d, 0.4) * 0.5, square(f2, d, 0.45) * 0.5)
    tone = onepole_lp(tone, 2200)
    e = np.minimum(t_(d) / 0.02, 1) * np.minimum((d - t_(d)) / 0.05, 1)
    return tone * e


def crash():
    d = 1.4
    n = noise(d)
    hit = onepole_lp(n, 4000) * env(len(n), 0.001, 0.25)
    metal = np.zeros(len(n))
    for f in (310, 467, 733, 1190, 1645, 2210):
        metal += sine(f * rng.uniform(0.97, 1.03), d) * env(len(n), 0.001, rng.uniform(0.2, 0.6)) * rng.uniform(0.2, 0.5)
    thud = sine(np.linspace(90, 35, len(n)), d) * env(len(n), 0.002, 0.18) * 1.5
    debris = np.zeros(len(n))
    for k in range(14):
        p = hp(noise(0.03), 2500) * env(int(SR * 0.03), 0.0005, 0.01) * rng.uniform(0.2, 0.5)
        debris = mix(debris, at(p, rng.uniform(0.15, 1.0)))
    return mix(hit, metal, thud, pad(debris, d))


def glass():
    d = 1.0
    out = hp(noise(0.05), 3000) * env(int(SR * 0.05), 0.0005, 0.02)
    for k in range(22):
        f = rng.uniform(2500, 7000)
        p = sine(f, 0.12) * env(int(SR * 0.12), 0.0005, 0.04) * rng.uniform(0.1, 0.35)
        out = mix(out, at(p, rng.uniform(0.0, 0.7)))
    return pad(out, d)


def splash():
    d = 1.1
    n = noise(d)
    body = onepole_lp(n, np.linspace(3000, 600, len(n))) * env(len(n), 0.01, 0.35)
    plop = sine(np.linspace(300, 80, int(SR * 0.2)), 0.2) * env(int(SR * 0.2), 0.002, 0.06)
    return mix(body, plop)


def wave_crash():
    # a swell slapping the sea wall: low thump, then a hissing sheet of spray falling back
    d = 2.6
    n = noise(d)
    slap = onepole_lp(noise(0.25), 400) * env(int(SR * 0.25), 0.004, 0.12) * 1.6
    hiss = onepole_lp(hp(n, 900), np.linspace(6000, 1800, len(n))) * env(len(n), 0.08, 1.1, 2.5)
    rumble = onepole_lp(n, 160) * env(len(n), 0.02, 0.9) * 1.2
    return reverb(mix(slap, hiss * 0.8, rumble), 0.3, 1.0)


def thunder():
    d = 4.5
    n = noise(d)
    rumble = onepole_lp(onepole_lp(n, 140), 160) * 6
    crack = onepole_lp(n, 2500) * env(len(n), 0.01, 0.25) * 0.8
    shape = env(len(n), 0.05, 1.8, 3.0) * (1 + 0.5 * np.sin(t_(d) * 7) * np.exp(-t_(d)))
    return (rumble + crack) * shape


def gunshot():
    d = 0.9
    n = noise(d)
    blast = onepole_lp(n, 3000) * env(len(n), 0.0005, 0.06)
    boom = sine(np.linspace(110, 40, len(n)), d) * env(len(n), 0.001, 0.12) * 1.2
    return reverb(mix(blast, boom), 0.7, 0.8)


def door():
    d = 0.7
    creak = onepole_lp(saw(np.linspace(180, 140, int(SR * 0.45)) * (1 + 0.05 * np.sin(t_(0.45) * 40)), 0.45), 1500) * 0.25
    creak *= np.sin(np.linspace(0, np.pi, len(creak)))
    latch = mix(sine(np.linspace(200, 80, int(SR * 0.12)), 0.12) * env(int(SR * 0.12), 0.001, 0.04), hp(noise(0.02), 2000) * 0.4)
    return pad(mix(creak, at(latch, 0.45)), d)


def brass(f, d):
    """bright stab from stacked detuned saws with a filter sweep"""
    tone = mix(*(saw(f * m * (1 + det), d) * a for m, a in ((1, 1.0), (2, 0.5), (1.5, 0.35)) for det in (-0.004, 0.004)))
    fc = 600 + 3500 * env(len(tone), 0.02, 0.25)
    out = onepole_lp(tone, fc)
    e = np.minimum(t_(d) / 0.015, 1) * np.exp(-t_(d) * 1.2)
    return out * e


def drum(d=0.5):
    return mix(sine(np.linspace(150, 45, int(SR * d)), d) * env(int(SR * d), 0.001, 0.15) * 1.4,
               onepole_lp(noise(d), 1200) * env(int(SR * d), 0.001, 0.04) * 0.5)


def mission_pass():
    # "Ta-da-BAN!": two pickups and a big stab, original motif
    out = np.zeros(int(SR * 2.6))
    notes = ((0.0, 293.7, 0.16), (0.17, 349.2, 0.16), (0.36, 440.0, 1.9))
    for dl, f, d in notes:
        chord = mix(brass(f, d), brass(f * 1.26, d) * 0.6, brass(f * 1.5, d) * 0.6) if d > 1 else brass(f, d)
        out = mix(out, at(chord, dl))
        out = mix(out, at(drum(0.5 if d > 1 else 0.25), dl))
    out = mix(out, at(onepole_lp(noise(1.2), 6000) * env(int(SR * 1.2), 0.002, 0.6) * 0.25, 0.36))  # cymbal
    return reverb(out, 0.5, 1.4)


def mission_fail():
    out = np.zeros(int(SR * 2.2))
    for i, f in enumerate((392.0, 370.0, 349.2, 311.1)):
        d = 0.5 if i < 3 else 1.3
        out = mix(out, at(brass(f * 0.5, d) * 0.8, i * 0.32))
    return reverb(out, 0.5, 1.0)


def wanted_up():
    d = 0.7
    f = 700 + 500 * np.abs(np.sin(t_(d) * np.pi * 3))
    return onepole_lp(square(f, d, 0.5), 2500) * np.minimum((d - t_(d)) / 0.1, 1) * 0.6


def slowmo():
    d = 1.6
    drop = sine(np.linspace(180, 32, int(SR * d)), d) * env(int(SR * d), 0.01, 0.9) * 1.3
    rev = whoosh(0.8, True)
    return mix(rev * 0.6, at(drop, 0.6))


def bid_ding():
    d = 1.2
    out = np.zeros(int(SR * d))
    for f, a in ((1318.5, 1), (2637, 0.4), (3955, 0.15)):
        out += sine(f, d) * a * env(int(SR * d), 0.001, 0.5)
    return out


def crowd_burst(kind):
    """many voices = many band-passed noise 'syllables' with formant-ish bands"""
    d = 2.2 if kind != "gasp" else 1.4
    out = np.zeros(int(SR * d))
    voices = 26
    for v in range(voices):
        f0 = rng.uniform(110, 260)
        if kind == "gasp":
            n = noise(0.6)
            s = biquad_bp(n, rng.uniform(900, 1800), 2.0) * np.sin(np.linspace(0, np.pi, len(n))) ** 0.6
            out = mix(out, at(s * rng.uniform(0.3, 0.8), rng.uniform(0.0, 0.12)))
        else:
            # laugh: "ha ha ha" pulses; cheer: sustained "ayyy" with rising pitch
            dur = rng.uniform(0.9, 1.8)
            tt = t_(dur)
            if kind == "laugh":
                am = np.clip(np.sin(2 * np.pi * rng.uniform(4.5, 6.5) * tt), 0, 1) ** 1.5 * np.exp(-tt * 1.2)
                f = f0 * (1 + 0.15 * np.exp(-tt * 2))
            else:
                am = np.minimum(tt / 0.08, 1) * np.exp(-tt * 0.9)
                f = f0 * (1.3 + 0.3 * np.minimum(tt * 3, 1))
            g = saw(f, dur)
            g = biquad_bp(g, rng.uniform(600, 1000), 1.5) + 0.5 * biquad_bp(g, rng.uniform(1200, 2400), 3.0)
            out = mix(out, at(g * am * rng.uniform(0.3, 1.0), rng.uniform(0.0, 0.3)))
    out = pad(out, d)
    return reverb(out, 0.5, 1.0) * np.minimum((d - t_(len(out) / SR)) / 0.4, 1)[: len(out)] if False else reverb(out, 0.5, 1.0)


# ------------------------------------------------------------------ loops
def rain_loop(d=6.0):
    n = noise(d)
    hiss = onepole_lp(hp(n, 400), 5000) * 0.35
    patter = np.zeros(len(n))
    for k in range(int(d * 90)):
        drop = hp(noise(0.015), 1500) * env(int(SR * 0.015), 0.0003, 0.004) * rng.uniform(0.2, 1.0)
        patter = mix(patter, at(drop, rng.uniform(0, d - 0.02)))
    roof = onepole_lp(n, 300) * 0.6
    return loopify(pad(mix(hiss, patter[:len(n)] * 0.6, roof), d))


def city_loop(d=8.0):
    n = noise(d)
    hum = onepole_lp(onepole_lp(n, 120), 150) * 4 + onepole_lp(hp(n, 200), 900) * 0.25
    out = hum
    for k in range(5):  # distant horns, softened by distance
        h = onepole_lp(horn(rng.uniform(380, 560), rng.uniform(380, 620), rng.uniform(0.15, 0.5)), 1200) * rng.uniform(0.05, 0.15)
        out = mix(out, at(h, rng.uniform(0.5, d - 1.0)))
    return loopify(pad(out, d))


def sea_loop(d=8.0):
    n = noise(d)
    tt = t_(d)
    swell = (0.35 + 0.65 * (0.5 + 0.5 * np.sin(2 * np.pi * tt / d * 2 - 1.5)) ** 2)
    wash = onepole_lp(n, 600 + 1800 * swell) * swell
    return loopify(wash + onepole_lp(n, 120) * 1.5)


def murmur_loop(d=6.0):
    out = np.zeros(int(SR * d))
    for v in range(18):
        f0 = rng.uniform(100, 240)
        tt = t_(d)
        syl = np.clip(np.sin(2 * np.pi * rng.uniform(2.5, 4.5) * tt + rng.uniform(0, 6)), 0, 1) ** 2
        talk = (np.sin(2 * np.pi * tt / rng.uniform(2, 5) + rng.uniform(0, 6)) > -0.2).astype(float)
        g = saw(f0 * (1 + 0.08 * np.sin(2 * np.pi * 1.3 * tt + v)), d)
        g = biquad_bp(g, rng.uniform(500, 900), 1.2)
        out += g * syl * onepole_lp(talk, 6) * rng.uniform(0.3, 1.0)
    return loopify(reverb(out, 0.5, 0.5)[: int(SR * d)])


def shop_loop(d=8.0):
    """Inside a shop: a few close voices, a fan hum, the odd clink of glass or coins."""
    tt = t_(d)
    talk = murmur_loop(d) * 0.35
    fan = onepole_lp(noise(d), 300) * 0.25 * (1 + 0.15 * np.sin(2 * np.pi * 3.1 * tt)) + sine(50, d) * 0.03
    clinks = np.zeros(int(SR * d))
    for _ in range(6):
        f = rng.uniform(2500, 4800)
        clinks = mix(clinks, at(sine(f, 0.25) * env(int(SR * 0.25), 0.001, 0.08) * rng.uniform(0.05, 0.14), rng.uniform(0.2, d - 0.5), d))
    return loopify(mix(talk[: int(SR * d)], fan, clinks))


def engine_loop(d=1.0, base=38.0, two_stroke=False):
    # integer number of cycles in the loop so pitch-scaling stays seamless
    f = round(base * d) / d
    tt = t_(d)
    if two_stroke:
        pulses = (np.sin(2 * np.pi * f * tt) > 0.6).astype(float)
        tone = onepole_lp(pulses, 900) + 0.3 * onepole_lp(noise(d), 500) * pulses
    else:
        tone = mix(*(saw(f * h, d) * a for h, a in ((1, 1.0), (2, 0.6), (3, 0.3), (0.5, 0.5))))
        tone = onepole_lp(tone, 700) * (1 + 0.25 * np.sin(2 * np.pi * f * 0.5 * tt))
        tone += onepole_lp(noise(d), 300) * 0.4
    return tone


def siren_loop(d=4.0):
    tt = t_(d)
    f = 650 + 350 * (0.5 + 0.5 * np.sin(2 * np.pi * tt / d * 2))
    return onepole_lp(mix(square(f, d, 0.5) * 0.4, saw(f * 1.005, d) * 0.4), 2500)


def wind_loop(d=6.0):
    n = noise(d)
    tt = t_(d)
    fc = 400 + 500 * (0.5 + 0.5 * np.sin(2 * np.pi * tt / d * 3))
    return loopify(onepole_lp(n, fc) - onepole_lp(n, fc * 0.4))


def room_loop(d=5.0):
    n = noise(d)
    return loopify(onepole_lp(onepole_lp(n, 250), 300) * 3 + sine(50, d) * 0.03)


# ------------------------------------------------------------------ voice syllables
# Characters "speak" in short pitched syllables (an original babble language),
# until real recorded lines exist. Each timbre has 5 vowels; the game picks a
# timbre + pitch per character from data/voices.json.
VOWELS = {"a": (800, 1200, 2500), "e": (500, 1800, 2500), "i": (320, 2300, 3000), "o": (500, 850, 2400), "u": (350, 700, 2300)}
TIMBRES = {
    "deep":   dict(f0=95,  growl=0.25, breath=0.08, bright=0.8),
    "gruff":  dict(f0=115, growl=0.45, breath=0.15, bright=0.9),
    "mid":    dict(f0=135, growl=0.05, breath=0.05, bright=1.0),
    "smooth": dict(f0=125, growl=0.0,  breath=0.12, bright=0.85),
    "high":   dict(f0=210, growl=0.0,  breath=0.06, bright=1.1),
    "female": dict(f0=230, growl=0.0,  breath=0.1,  bright=1.15),
    "raspy":  dict(f0=150, growl=0.2,  breath=0.35, bright=1.0),
}


def syllable(timbre, vowel):
    p = TIMBRES[timbre]
    d = 0.16
    tt = t_(d)
    f0 = p["f0"] * (1 + 0.06 * np.exp(-tt * 20)) * (1 + 0.015 * np.sin(2 * np.pi * 5.5 * tt))
    if p["growl"] > 0:
        f0 = f0 * (1 + p["growl"] * 0.08 * np.sin(2 * np.pi * 31 * tt))
    src = saw(f0, d) + p["breath"] * noise(d)
    f1, f2, f3 = VOWELS[vowel]
    sc = 1.15 if timbre in ("female", "high") else 1.0
    out = biquad_bp(src, f1 * sc, 5) * 1.0 + biquad_bp(src, f2 * sc * p["bright"], 8) * 0.6 + biquad_bp(src, f3 * sc, 10) * 0.25
    e = np.minimum(tt / 0.012, 1) * np.minimum((d - tt) / 0.04, 1)
    cons = hp(noise(0.02), 2500) * env(int(SR * 0.02), 0.001, 0.008) * 0.3  # consonant onset
    return mix(cons, out * e)


def main():
    only = set(sys.argv[2:])

    def want(n):
        return not only or n in only

    one = {
        "punch_light": lambda: punch(False), "punch_heavy": lambda: punch(True), "whoosh": whoosh,
        "step_0": lambda: footstep(0), "step_1": lambda: footstep(1), "step_2": lambda: footstep(2),
        "gavel": gavel, "cash": cash, "coin": coin, "ui_click": ui_click, "ui_back": ui_back,
        "horn_car": horn, "horn_taxi": lambda: horn(466, 554, 0.4), "horn_rickshaw": lambda: horn(620, 740, 0.25),
        "crash": crash, "glass": glass, "splash": splash, "thunder": thunder, "gunshot": gunshot, "door": door,
        "mission_pass": mission_pass, "mission_fail": mission_fail, "wanted_up": wanted_up, "slowmo": slowmo,
        "bid_ding": bid_ding, "crowd_gasp": lambda: crowd_burst("gasp"), "crowd_laugh": lambda: crowd_burst("laugh"),
        "crowd_cheer": lambda: crowd_burst("cheer"),
        "step_wood_0": lambda: step_surface("wood", 0), "step_wood_1": lambda: step_surface("wood", 1),
        "step_carpet_0": lambda: step_surface("carpet", 0), "step_carpet_1": lambda: step_surface("carpet", 1),
        "step_wet_0": lambda: step_surface("wet", 0), "step_wet_1": lambda: step_surface("wet", 1),
        "thud_wood": thud_wood, "clang_bin": clang_bin, "thud_box": thud_box,
        "body_fall": body_fall, "wave_crash": wave_crash, "camera_click": camera_click, "car_door": car_door, "shop_bell": shop_bell,
    }
    for name, fn in one.items():
        if want(name):
            save("sfx", name, fn())
    loops = {
        "rain": rain_loop, "city": city_loop, "sea": sea_loop, "murmur": murmur_loop, "wind": wind_loop, "room": room_loop,
        "engine_car": lambda: engine_loop(1.0, 38.0), "engine_rickshaw": lambda: engine_loop(1.0, 26.0, True),
        "engine_bike": lambda: engine_loop(1.0, 52.0, True), "siren": siren_loop, "shop": shop_loop,
    }
    for name, fn in loops.items():
        if want(name):
            save("amb", name, fn(), 0.7)
    for tb in TIMBRES:
        for v in VOWELS:
            if want("voice") or want(tb):
                save("voice_syl", "%s_%s" % (tb, v), syllable(tb, v), 0.8)


main()
