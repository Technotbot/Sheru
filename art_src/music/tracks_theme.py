"""Sheru's aura theme family + place music (shops, mall, auction hall, chase, fight)."""
import numpy as np
import dsp
from seq import Track, deg, motif, vary, play_phrase

# The Sheru motif: slow, heavy, phrygian-dominant swagger (Sa  Pa  komal Dha  Pa  Ga)
SHERU = [(0, 1.5, 0), (1.5, 0.5, 4), (2, 2, 5), (4, 1, 4), (5, 1, 2), (6, 2, 0)]


def sheru_theme():
    """Main aura anthem (~100 s): drone + choir intro, motif on shehnai, trap
    half-time with dhol, brass drop, bansuri bridge, full final statement."""
    tr = Track(84, 36, seed=47)
    R, M = 50, "phrygdom"          # D
    for b in range(0, 36, 2):      # low drone throughout
        tr.note(dsp.strings, R - 12, b, 0, 8, 0.8, 0, 0.3, attack=0.8)
        tr.note(dsp.strings, R - 5, b, 0, 8, 0.5, 0.2, 0.3, attack=0.8)
    # intro: choir swell + boom
    tr.add(dsp.boom(4.0), tr.t(0), 0.9, 0, 0.3)
    tr.note(dsp.choir, R, 0, 0, 8, 0.8, -0.2, 0.6)
    tr.note(dsp.choir, R + 7, 0, 0, 8, 0.6, 0.2, 0.6)
    play_phrase(tr, dsp.bansuri, SHERU, R, M, 2, 1, 0.8, 0.1, 0.6, glide_in=True)
    tr.add(dsp.riser(3.0), tr.t(4) - 3.0, 0.8, 0, 0.3)
    # A: shehnai states the motif over half-time trap + dhol
    for b in range(4, 36):
        sec = "A" if b < 12 else "B" if b < 20 else "C" if b < 28 else "D"
        if sec in ("A", "B", "D"):
            tr.hit(dsp.kick(0.6, 48), b, 0, 1.0, 0, 0.02)
            tr.hit(dsp.dhol("dagga"), b, 1.5, 0.7, -0.15, 0.1)
            tr.hit(dsp.clap(), b, 2, 0.8, 0, 0.25)
            tr.hit(dsp.dhol("both"), b, 3.5, 0.5, 0.15, 0.1)
            tr.pattern(lambda: dsp.hat(), "x.x.x.x.x.xxx.x." if b % 2 else "x.x.x.x.x.x.x.x.", b, 0.6, 0.3, 0.02)
            if b % 4 == 3:
                tr.pattern(lambda: dsp.dhol("tilli"), "....x.x.xxxxXXXX"[:16], b, 0.5, -0.3, 0.1)
        if sec in ("A", "B", "D"):
            bassn = [0, 0, 5, 4][(b // 2) % 4]
            tr.note(lambda f, d: dsp.bass(f, d, "808"), deg(R, M, bassn, -2), b, 0, 1.5, 0.9, 0, 0.0)
            tr.note(lambda f, d: dsp.bass(f, d, "808"), deg(R, M, bassn, -2), b, 2.5, 1.0, 0.6, 0, 0.0)
    for b in range(4, 12, 2):
        m = SHERU if b % 4 == 0 else vary(SHERU, tr.rng, "answer")
        play_phrase(tr, dsp.shehnai, m, R, M, b, 1, 0.9, 0.0, 0.3, glide_in=True)
    # B: brass stabs answer the motif, sitar ostinato
    for b in range(12, 20):
        for bt in (0, 0.75, 2.5):
            for iv in (0, 7, 12):
                tr.note(lambda f, d: dsp.brass(f, d, True), deg(R, M, [0, 0, 5, 4][(b // 2) % 4]) + iv, b, bt, 0.5, 0.5, (iv - 6) / 12, 0.3)
        for i in range(8):
            tr.note(dsp.sitar, deg(R, M, [0, 4, 5, 4, 2, 4, 1, 0][i], 1), b, i * 0.5, 0.5, 0.35, 0.35, 0.3)
    play_phrase(tr, dsp.shehnai, vary(SHERU, tr.rng, "up"), R, M, 16, 1, 0.8, 0, 0.35, glide_in=True)
    # C: bridge, drums out: bansuri over strings, slow-mo feel
    for b in range(20, 28, 2):
        tr.note(dsp.strings, deg(R, M, [5, 4, 3, 4][(b - 20) // 2]), b, 0, 8, 0.6, -0.3, 0.4)
        tr.note(dsp.strings, deg(R, M, [0, 6, 5, 6][(b - 20) // 2]) + 12, b, 0, 8, 0.4, 0.3, 0.4)
    play_phrase(tr, dsp.bansuri, motif(tr.rng, "slow"), R, M, 20, 1, 0.8, 0.1, 0.5, glide_in=True)
    play_phrase(tr, dsp.bansuri, vary(SHERU, tr.rng, "answer"), R, M, 24, 1, 0.8, 0.1, 0.5, glide_in=True)
    tr.add(dsp.riser(3.0), tr.t(28) - 3.0, 0.9, 0, 0.3)
    tr.add(dsp.boom(3.0), tr.t(28), 0.8, 0, 0.3)
    # D: everything, motif in octaves on shehnai + brass, choir
    for b in range(28, 36, 2):
        play_phrase(tr, dsp.shehnai, SHERU, R, M, b, 1, 0.8, -0.1, 0.3, glide_in=True)
        play_phrase(tr, lambda f, d: dsp.brass(f, d), SHERU, R, M, b, 0, 0.5, 0.15, 0.3)
        tr.note(dsp.choir, R + 12, b, 0, 8, 0.4, 0, 0.6)
    tr.add(dsp.timpani(73, 2.0), tr.t(35, 2), 0.8, 0, 0.3)
    return tr.render(2.4, 0.3)


def sheru_entrance():
    tr = Track(84, 4, seed=7)
    R, M = 50, "phrygdom"
    tr.add(dsp.boom(4.0), 0, 1.0, 0, 0.3)
    tr.note(dsp.choir, R, 0, 0, 12, 0.7, 0, 0.6)
    tr.note(dsp.strings, R - 12, 0, 0, 14, 0.8, 0, 0.4)
    play_phrase(tr, lambda f, d: dsp.brass(f, d), SHERU, R, M, 0, 0, 0.8, 0, 0.35)
    play_phrase(tr, dsp.shehnai, SHERU, R, M, 0, 1, 0.7, 0, 0.35, glide_in=True)
    tr.add(dsp.timpani(73, 2.5), tr.t(2), 0.9, 0, 0.3)
    return tr.render(2.6, 0.35)


def sheru_slowmo():
    tr = Track(60, 2, seed=9)
    R, M = 50, "phrygdom"
    rv = dsp.riser(1.2)[::-1]
    tr.add(rv * 0.0 + dsp.riser(1.2), 0, 0.6, 0, 0.4)
    tr.note(dsp.pad, R - 12, 0, 0, 8, 1.2, 0, 0.6)
    play_phrase(tr, dsp.bansuri, SHERU[:4], R, M, 0, 1, 0.9, 0, 0.8, glide_in=True)
    return tr.render(3.2, 0.5)


def boss_win():
    tr = Track(96, 6, seed=11)
    R, M = 50, "mixo"
    tr.add(dsp.boom(2.5), 0, 0.8, 0, 0.3)
    for b in range(6):
        tr.hit(dsp.dhol("both"), b, 0, 0.8)
        tr.pattern(lambda: dsp.dhol("tilli"), "x.xxx.x.x.xxx.x.", b, 0.4, 0.2, 0.1)
        tr.note(dsp.strings, deg(R, M, [0, 3, 4, 0, 3, 4][b]), b, 0, 4, 0.6, 0, 0.3)
    play_phrase(tr, lambda f, d: dsp.brass(f, d), [(s, l, d) for s, l, d in SHERU], R, M, 0, 0, 0.8, 0, 0.3)
    play_phrase(tr, dsp.shehnai, vary(SHERU, tr.rng, "up"), R, M, 2, 1, 0.8, 0, 0.3, glide_in=True)
    play_phrase(tr, lambda f, d: dsp.brass(f, d), vary(SHERU, tr.rng, "answer"), R, M, 4, 0, 0.8, 0, 0.3)
    return tr.render(2.0, 0.3)


def shop_sitar(seed=3):
    """Yaman alaap-style: tanpura drone, sitar phrases, soft tabla theka."""
    tr = Track(76, 24, seed=seed)
    R, M = 52, "lydian"
    for b in range(24):
        for i, iv in enumerate((7, 12, 12, 0)):          # tanpura Pa Sa Sa Sa(low)
            tr.note(lambda f, d: dsp.ks(f, d, 0.4, 0.9995) * 0.25, R - 12 + iv, b, i, 2.5, 0.35, (i - 1.5) / 3, 0.5)
        if b >= 4:
            for i, bol in enumerate(["dha", "dhin", "dhin", "dha", "dha", "dhin", "dhin", "dha"]):
                tr.hit(dsp.tabla(bol, 1.0), b, i * 0.5, 0.45, 0.25, 0.2)
    for b in range(2, 24, 2):
        m = motif(tr.rng, "slow" if b < 8 else "filmy", span=8)
        play_phrase(tr, lambda f, d: dsp.sitar(f, d), m, R, M, b, 1, 0.8, -0.15, 0.35)
    return tr.render(2.2, 0.3, target=0.12)


def shop_lofi(seed=5):
    tr = Track(78, 24, swing=0.18, seed=seed)
    return lofi_body(tr, 53, seed, mellow=True)


def lofi_body(tr, R, seed, mellow=False, rain=False):
    M = "dorian"
    prog = [(1, [0, 2, 4, 6]), (4, [0, 2, 4, 6]), (0, [0, 2, 4, 6]), (5, [0, 2, 4])]
    for b in range(tr.bars):
        root_d, shape = prog[b % 4]
        for i, sd in enumerate(shape):
            tr.note(dsp.epiano, deg(R, M, root_d + sd, 0), b, 0.02 * i, 3.5, 0.55, (i - 1.5) / 4, 0.3)
        tr.note(lambda f, d: dsp.bass(f, d, "sub"), deg(R, M, root_d, -2), b, 0, 1.5, 0.6, 0, 0)
        tr.note(lambda f, d: dsp.bass(f, d, "sub"), deg(R, M, root_d, -2), b, 2.5, 1.0, 0.45, 0, 0)
        if b >= 2:
            tr.pattern(lambda: dsp.kick(0.35, 52, 0.4), "x.......x.x.....", b, 0.75, 0, 0)
            tr.pattern(lambda: lp_snare(), "....x.......x...", b, 0.55, 0, 0.15)
            tr.pattern(lambda: dsp.hat(0.05), "x.xxx.x.x.xxx.xg", b, 0.35, 0.3, 0.05)
    for b in range(4, tr.bars, 4):
        inst = dsp.bansuri if (b // 4) % 2 else (lambda f, d: dsp.sitar(f, d) * 0.6)
        play_phrase(tr, inst, motif(tr.rng, "lofi"), R, M, b, 1, 0.5, 0.2, 0.4, glide_in=True)
    L, Rr = tr.render(1.6, 0.25, 4000, target=0.11 if mellow else 0.13)
    vin = dsp.vinyl(len(L))
    L, Rr = dsp.lp(L, 7500) + vin, dsp.lp(Rr, 7500) + vin
    if rain:
        rn = dsp.lp(dsp.hp(dsp.noise(len(L)), 1500), 6000) * 0.025
        L, Rr = L + rn, Rr + dsp.noise(len(L)) * 0.0
    return L, Rr


def lp_snare():
    return dsp.lp(dsp.snare(0.2, 200), 3500)


def mall_pop(seed=8):
    tr = Track(118, 32, seed=seed)
    R, M = 55, "major"
    prog = [0, 4, 5, 3]
    for b in range(32):
        c = prog[(b // 2) % 4]
        tr.pattern(lambda: dsp.kick(0.3, 58), "x...x...x...x...", b, 0.8, 0, 0)
        tr.pattern(dsp.clap, "....x.......x...", b, 0.6, 0, 0.2)
        tr.pattern(lambda: dsp.hat(0.05), "..x...x...x...x.", b, 0.5, 0.3, 0.05)
        tr.pattern(dsp.shaker, "xxxxxxxxxxxxxxxx", b, 0.3, -0.3, 0.05)
        for i in range(8):
            tr.note(lambda f, d: dsp.bass(f, d, "pluck"), deg(R, M, c, -2) + (12 if i % 2 else 0), b, i * 0.5, 0.45, 0.6, 0, 0)
        for iv in (0, 2, 4):
            tr.note(dsp.pad, deg(R, M, c + iv), b, 0, 4, 0.8, 0, 0.3)
    for b in range(8, 32, 4):
        m = motif(tr.rng, "filmy", span=7)
        play_phrase(tr, dsp.pluck_synth, m, R, M, b, 1, 0.7, 0.1, 0.3)
        play_phrase(tr, dsp.pluck_synth, vary(m, tr.rng, "answer"), R, M, b + 2, 1, 0.7, -0.1, 0.3)
    return tr.render(1.4, 0.2, target=0.12)


def auction_orchestral(seed=13):
    """Grand, tense waltz for the boli hall (3/4)."""
    tr = Track(132, 48, bpb=3, seed=seed)
    R, M = 50, "harmminor"
    prog = [0, 0, 3, 3, 4, 4, 0, 4]
    for b in range(48):
        c = prog[b % 8]
        tr.note(dsp.strings, deg(R, M, c, -1), b, 0, 1, 0.7, -0.3, 0.4, attack=0.03)
        for bt in (1, 2):
            for iv in (2, 4):
                tr.note(dsp.strings, deg(R, M, c + iv), b, bt, 0.8, 0.35, 0.3, 0.4, attack=0.03)
        if b % 8 == 7:
            tr.add(dsp.timpani(dsp.midi_hz(deg(R, M, 4, -2)), 1.2), tr.t(b, 0), 0.6, 0, 0.3)
        if b % 2 == 0:
            for k in range(6):          # harp arpeggio
                tr.note(lambda f, d: dsp.ks(f, d, 0.5, 0.998) * 0.4, deg(R, M, c + [0, 2, 4, 7, 9, 11][k], 1), b, k * 0.25, 1.5, 0.35, 0.4, 0.5)
    for b in range(8, 48, 8):
        m = motif(tr.rng, "slow", span=8)
        m3 = [(s * 0.75, l * 0.75, d) for s, l, d in m]
        play_phrase(tr, dsp.strings, m3, R, M, b, 1, 1.0, 0, 0.4)
        play_phrase(tr, lambda f, d: dsp.brass(f, d) * 0.6, vary(m3, tr.rng, "answer"), R, M, b + 4, 0, 0.8, 0, 0.4)
    return tr.render(2.8, 0.35, target=0.12)


def chase_tension(seed=17):
    tr = Track(140, 32, seed=seed)
    R, M = 50, "phrygdom"
    for b in range(32):
        for i in range(16):           # spiccato ostinato
            d = [0, 0, 1, 0, 0, 0, 4, 0, 0, 0, 1, 0, 5, 4, 1, 0][i]
            tr.note(lambda f, du: dsp.strings(f, du, 0.005), deg(R, M, d, 0), b, i * 0.25, 0.22, 0.55, -0.2, 0.2)
        tr.pattern(lambda: dsp.dhol("dagga"), "x..x..x...x..x..", b, 0.8, 0, 0.1)
        tr.pattern(lambda: dsp.dhol("tilli"), "..x...x.x.x...xx", b, 0.5, 0.3, 0.1)
        tr.pattern(lambda: dsp.kick(0.4, 45), "x.......x.......", b, 0.8, 0, 0)
        if b >= 8:
            tr.pattern(lambda: dsp.hat(0.04), "xxxxxxxxxxxxxxxx", b, 0.35, 0.2, 0.02)
            tr.note(lambda f, d: np.tanh(dsp.bass(f, d, "sub") * 3) * 0.5, deg(R, M, 0, -2), b, 0, 4, 0.8, 0, 0)
        if b % 8 == 7:
            for iv in (0, 7, 12):
                tr.note(lambda f, d: dsp.brass(f, d, True), deg(R, M, 1, 0) + iv, b, 3, 1, 0.7, 0, 0.3)
    for b in range(16, 32, 4):
        play_phrase(tr, dsp.shehnai, motif(tr.rng, "chase"), R, M, b, 1, 0.6, 0, 0.3, glide_in=True)
    return tr.render(1.6, 0.25, target=0.15)


def fight(seed=19):
    tr = Track(124, 24, seed=seed)
    R, M = 45, "phrygdom"
    for b in range(24):
        tr.pattern(lambda: dsp.kick(0.35, 50), "x.....x...x.....", b, 0.9, 0, 0)
        tr.pattern(lambda: dsp.snare(), "....x.......x...", b, 0.7, 0, 0.2)
        tr.pattern(lambda: dsp.dhol("tilli"), "x.xxx.x.x.xxx.xx", b, 0.45, 0.25, 0.1)
        for i, d in enumerate([0, 0, 1, 0, 4, 3, 1, 0]):
            tr.note(lambda f, du: np.tanh(dsp.sitar(f, du) * 3) * 0.4, deg(R, M, d, 1), b, i * 0.5, 0.45, 0.55, -0.25, 0.15)
        tr.note(lambda f, d: dsp.bass(f, d, "808"), deg(R, M, 0, -1), b, 0, 2, 0.8, 0, 0)
    return tr.render(1.4, 0.2, target=0.16)
