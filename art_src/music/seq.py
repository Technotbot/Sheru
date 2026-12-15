"""Tiny sequencer: bars/beats -> seconds, two buses (dry + reverb send),
scales and a motif-based melody writer with Indian ornaments."""
import numpy as np
import dsp
from dsp import SR, secs, midi_hz

MODES = {
    "major": [0, 2, 4, 5, 7, 9, 11],          # Bilawal
    "mixo": [0, 2, 4, 5, 7, 9, 10],           # Khamaj
    "dorian": [0, 2, 3, 5, 7, 9, 10],         # Kafi
    "minor": [0, 2, 3, 5, 7, 8, 10],          # Asavari
    "phrygdom": [0, 1, 4, 5, 7, 8, 10],       # Bhairav-ish / hijaz: the aura sound
    "bhairavi": [0, 1, 3, 5, 7, 8, 10],
    "lydian": [0, 2, 4, 6, 7, 9, 11],         # Yaman
    "harmminor": [0, 2, 3, 5, 7, 8, 11],
}


def deg(root, mode, d, octave=0):
    sc = MODES[mode]
    o, i = divmod(d, 7)
    return root + sc[i] + 12 * (o + octave)


class Track:
    def __init__(self, bpm, bars, bpb=4, swing=0.0, tail=3.0, seed=1):
        self.bpm, self.bars, self.bpb, self.swing = bpm, bars, bpb, swing
        self.beat = 60.0 / bpm
        self.length = bars * bpb * self.beat
        n = secs(self.length + tail)
        self.dry = [np.zeros(n), np.zeros(n)]
        self.wet = np.zeros(n)
        self.rng = np.random.default_rng(seed)

    def t(self, bar, beat=0.0):
        b = bar * self.bpb + beat
        frac = (b * 4) % 2
        if self.swing and abs(frac - 1.0) < 1e-6:     # off 16ths pushed late
            b += self.swing * 0.25
        return b * self.beat

    def add(self, sig, at, gain=1.0, pan=0.0, send=0.15):
        if sig is None or len(sig) == 0:
            return
        s0 = secs(at)
        n = len(self.wet)
        if s0 >= n:
            return
        sig = sig[:n - s0] * gain
        L, R = dsp.pan(sig, pan)
        self.dry[0][s0:s0 + len(sig)] += L
        self.dry[1][s0:s0 + len(sig)] += R
        self.wet[s0:s0 + len(sig)] += sig * send

    def hit(self, sig, bar, beat, gain=1.0, pan=0.0, send=0.1, human=0.004):
        jitter = self.rng.normal(0, human) if human else 0.0
        self.add(sig, max(0.0, self.t(bar, beat) + jitter), gain * (1 + self.rng.normal(0, 0.05)), pan, send)

    def pattern(self, sig_fn, pat, bar, gain=1.0, pan=0.0, send=0.1, steps=16):
        """pat like 'x..x..x.' over one bar; 'X' accent, 'x' normal, 'g' ghost"""
        step = self.bpb / steps
        for i, ch in enumerate(pat):
            if ch in "xXg":
                g = {"X": 1.2, "x": 1.0, "g": 0.35}[ch]
                self.hit(sig_fn(), bar, i * step, gain * g, pan, send)

    def note(self, inst, midi, bar, beat, beats, gain=1.0, pan=0.0, send=0.2, **kw):
        dur = beats * self.beat
        sig = inst(midi_hz(midi), dur, **kw)
        self.add(sig, self.t(bar, beat), gain, pan, send)

    def render(self, room=2.0, wet_mix=0.35, bright=5500, target=0.16):
        L, R = dsp.reverb(self.wet, room, 1.0, bright)
        out_l = self.dry[0] + L * wet_mix
        out_r = self.dry[1] + R * wet_mix
        return dsp.master(out_l, out_r, target)


# ------------------------------------------------------------------ melody writer
RHYTHMS = {
    # (start beat, length) per 2-bar phrase, 4/4
    "aura": [[(0, 1.5), (1.5, 0.5), (2, 2), (4, 1), (5, 1), (6, 2)],
             [(0, 0.75), (0.75, 0.75), (1.5, 2.5), (4.5, 0.5), (5, 0.5), (5.5, 2.5)]],
    "filmy": [[(0, 0.5), (0.5, 0.5), (1, 1), (2, 0.5), (2.5, 1.5), (4, 1), (5, 0.5), (5.5, 0.5), (6, 2)],
              [(0, 1), (1, 0.5), (1.5, 0.5), (2, 2), (4, 0.5), (4.5, 0.5), (5, 0.5), (5.5, 2.5)]],
    "bhangra": [[(0, 0.5), (0.5, 0.25), (0.75, 0.25), (1, 0.5), (1.5, 0.5), (2, 1), (3, 1), (4, 0.5), (4.5, 0.5), (5, 0.5), (5.5, 0.5), (6, 2)]],
    "slow": [[(0, 2), (2, 1), (3, 1), (4, 3), (7, 1)], [(0, 1), (1, 1), (2, 2), (4, 4)]],
    "lofi": [[(0.5, 0.5), (1, 1), (2.5, 0.5), (3, 1), (4.5, 1.5), (6, 2)]],
    "gully": [[(0, 0.25), (0.25, 0.25), (0.5, 0.5), (1.5, 0.5), (2, 0.25), (2.25, 0.75), (4, 0.5), (4.75, 0.25), (5, 1), (6.5, 0.5), (7, 1)]],
    "chase": [[(0, 0.5), (0.5, 0.5), (1, 0.5), (1.5, 0.5), (2, 1), (3, 0.5), (3.5, 0.5), (4, 0.5), (4.5, 0.5), (5, 0.5), (5.5, 0.5), (6, 2)]],
}


def motif(rng, style, n_notes=None, span=5):
    rhy = RHYTHMS[style][rng.integers(len(RHYTHMS[style]))]
    if n_notes:
        rhy = rhy[:n_notes]
    d = int(rng.integers(0, 3))
    out = []
    for i, (st, ln) in enumerate(rhy):
        out.append((st, ln, d))
        step = int(rng.choice([-2, -1, -1, 1, 1, 2, 0, 3, -3], p=[.1, .22, .1, .22, .1, .1, .06, .05, .05]))
        d = int(np.clip(d + step, -2, span))
    # phrase ends on a stable degree (Sa, Ga or Pa)
    st, ln, _ = out[-1]
    out[-1] = (st, ln, int(rng.choice([0, 2, 4, 7])) if span >= 7 else int(rng.choice([0, 2, 4])))
    return out


def vary(m, rng, kind):
    if kind == "up":
        return [(s, l, d + 2) for s, l, d in m]
    if kind == "answer":
        out = list(m)
        s, l, _ = out[-1]
        out[-1] = (s, l, 0)
        if len(out) > 2:
            s2, l2, d2 = out[-2]
            out[-2] = (s2, l2, d2 - 1)
        return out
    if kind == "tail":
        k = len(m) // 2
        return m[:k] + [(s, l, d + int(rng.choice([-1, 1]))) for s, l, d in m[k:]]
    return m


def play_phrase(tr, inst, m, root, mode, bar, octave=0, gain=1.0, pan=0.0, send=0.25, glide_in=False, legato=1.0):
    prev = None
    for st, ln, d in m:
        midi = deg(root, mode, d, octave)
        kw = {}
        if glide_in and prev is not None and inst in (dsp.bansuri, dsp.shehnai):
            kw["f_from"] = midi_hz(prev)
        b = bar + int(st // tr.bpb)
        tr.note(inst, midi, b, st % tr.bpb, ln * legato, gain, pan, send, **kw)
        prev = midi
