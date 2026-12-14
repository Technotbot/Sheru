"""Five original car-radio stations, three tracks each. Each track is written
by a genre generator from a seed, so every song has its own key, tempo and tune."""
import numpy as np
import dsp
from seq import Track, deg, motif, vary, play_phrase, MODES
from tracks_theme import lofi_body


def gully(seed, R=45, bpm=90):
    """Bambaiyya Beats: boom-bap with tabla, 808, harmonium/sitar loop, scratches."""
    tr = Track(bpm, 32, swing=0.12, seed=seed)
    M = "minor" if seed % 2 else "phrygdom"
    rng = tr.rng
    loop = motif(rng, "gully", span=7)
    prog = [0, 0, 5, 6] if M == "minor" else [0, 1, 0, 6]
    for b in range(32):
        c = prog[(b // 2) % 4]
        drums = b >= 4 and not (16 <= b < 18)
        if drums:
            tr.pattern(lambda: dsp.kick(0.45, 50), "x.....x...x..x.." if b % 4 != 3 else "x.....x...x.x.x.", b, 0.95, 0, 0)
            tr.pattern(lambda: dsp.snare(0.22, 210), "....x.......x...", b, 0.8, 0, 0.15)
            tr.pattern(lambda: dsp.hat(0.05), "x.x.x.x.x.x.x.xx", b, 0.4, 0.25, 0.02)
            for i, bol in enumerate(["dha", "ke", "na", "ke", "dha", "na", "tin", "na"]):
                if rng.random() < 0.75:
                    tr.hit(dsp.tabla(bol, 0.95), b, i * 0.5 + 0.25, 0.35, -0.3, 0.1)
        tr.note(lambda f, d: dsp.bass(f, d, "808"), deg(R, M, c, -1), b, 0, 1.5, 0.85, 0, 0)
        if b % 2:
            tr.note(lambda f, d: dsp.bass(f, d, "808"), deg(R, M, c, -1), b, 2.75, 1.0, 0.6, 0, 0)
        for iv in (0, 2, 4):
            tr.note(dsp.harmonium, deg(R, M, c + iv, 1), b, 0, 4, 0.35, 0.2, 0.2)
        if b % 8 == 7:
            sc = dsp.riser(0.4)
            tr.add(sc[::-1], tr.t(b, 3.5), 0.4, 0.4, 0.1)      # scratch-ish sweep
    for b in range(8, 32, 4):
        m = loop if (b // 4) % 2 == 0 else vary(loop, rng, "tail")
        inst = (lambda f, d: dsp.sitar(f, d)) if b < 20 else dsp.bansuri
        play_phrase(tr, inst, m, R, M, b, 1, 0.65, 0.15, 0.25, glide_in=True)
    return tr.render(1.3, 0.2, target=0.15)


def filmy(seed, R=55, bpm=104, style="classic"):
    """Filmy Masala: keherwa dholak, strings and mandolin, harmonium, trumpets."""
    tr = Track(bpm, 36, seed=seed)
    rng = tr.rng
    M = {"classic": "major", "cabaret": "harmminor", "disco": "minor"}[style]
    prog = {"classic": [0, 5, 3, 4], "cabaret": [0, 3, 4, 0], "disco": [0, 5, 2, 6]}[style]
    A = motif(rng, "filmy", span=8)
    B = motif(rng, "filmy", span=8)
    for b in range(36):
        c = prog[(b // 2) % 4]
        if style == "disco":
            tr.pattern(lambda: dsp.kick(0.3, 58), "x...x...x...x...", b, 0.85, 0, 0)
            tr.pattern(dsp.clap, "....x.......x...", b, 0.5, 0, 0.2)
            tr.pattern(lambda: dsp.hat(0.05, True), "..x...x...x...x.", b, 0.35, 0.3, 0.05)
            for i in range(8):
                tr.note(lambda f, d: dsp.bass(f, d, "pluck"), deg(R, M, c, -2) + (12 if i % 2 else 0), b, i * 0.5, 0.45, 0.6, 0, 0)
        else:
            # keherwa: dha ge na ti | na ke dhi na
            for i, k in enumerate(["bass", "x", "x", "bass", "x", "bass", "x", "x"]):
                tr.hit(dsp.dholak("bass" if k == "bass" else "slap"), b, i * 0.5, 0.6, -0.2, 0.15)
            tr.pattern(lambda: dsp.manjira(0.4), "x...x...x...x...", b, 0.5, 0.35, 0.2)
            tr.note(lambda f, d: dsp.bass(f, d, "sub"), deg(R, M, c, -2), b, 0, 1, 0.6, 0, 0)
            tr.note(lambda f, d: dsp.bass(f, d, "sub"), deg(R, M, c + 4, -2), b, 2, 1, 0.5, 0, 0)
        for iv in (0, 2, 4):
            tr.note(dsp.strings, deg(R, M, c + iv), b, 0, 4, 0.5, (iv - 2) / 4, 0.35)
    lead = dsp.mandolin if style == "classic" else (dsp.harmonium if style == "cabaret" else dsp.pluck_synth)
    for b in range(4, 36, 8):
        play_phrase(tr, lead, A, R, M, b, 1, 0.8, -0.1, 0.3)
        play_phrase(tr, lead, vary(A, rng, "answer"), R, M, b + 2, 1, 0.8, -0.1, 0.3)
        play_phrase(tr, dsp.strings, B, R, M, b + 4, 1, 1.1, 0.1, 0.4)
        play_phrase(tr, lambda f, d: dsp.brass(f, d) * 0.7, vary(B, rng, "answer"), R, M, b + 6, 0, 0.7, 0.2, 0.3)
    return tr.render(2.0, 0.28, target=0.13)


def bhangra(seed, R=52, bpm=104):
    """Dhol Dhamaka: dhol chaal, tumbi riff, shehnai and baraat brass."""
    tr = Track(bpm, 32, swing=0.1, seed=seed)
    rng = tr.rng
    M = "mixo" if seed % 2 else "major"
    riff = motif(rng, "bhangra", span=5)
    for b in range(32):
        # chaal: DHA . na DHA . na DHA na (bass on 1, 2-and, 3-and..)
        tr.pattern(lambda: dsp.dhol("dagga"), "x..x..x.x..x..x." if b >= 2 else "x...............", b, 0.9, -0.05, 0.12)
        tr.pattern(lambda: dsp.dhol("tilli"), "..x..x.x.xx.x.xx" if b >= 2 else "................", b, 0.6, 0.15, 0.1)
        if b >= 8:
            tr.pattern(dsp.clap, "....x.......x...", b, 0.5, 0, 0.2)
            tr.pattern(lambda: dsp.kick(0.3, 55), "x.......x.......", b, 0.7, 0, 0)
        c = [0, 0, 6, 0][(b // 2) % 4] if M == "mixo" else [0, 3, 4, 0][(b // 2) % 4]
        tr.note(lambda f, d: dsp.bass(f, d, "pluck"), deg(R, M, c, -2), b, 0, 0.9, 0.6, 0, 0)
        tr.note(lambda f, d: dsp.bass(f, d, "pluck"), deg(R, M, c, -2), b, 1.5, 0.9, 0.5, 0, 0)
        play_phrase(tr, dsp.tumbi, riff, R, M, b - b % 2, 2, 0.55, 0.3, 0.15) if b % 2 == 0 and b >= 4 else None
    for b in range(8, 32, 4):
        m = motif(rng, "bhangra", span=7)
        play_phrase(tr, dsp.shehnai, m, R, M, b, 1, 0.75, -0.2, 0.3, glide_in=True)
        play_phrase(tr, lambda f, d: dsp.brass(f, d, True), vary(m, rng, "answer"), R, M, b + 2, 0, 0.6, 0.2, 0.3)
    return tr.render(1.5, 0.22, target=0.15)


def monsoon(seed, R=50, bpm=74):
    tr = Track(bpm, 28, swing=0.2, seed=seed)
    return lofi_body(tr, R, seed, rain=True)


def sufi(seed, R=50, bpm=82):
    """Sufi Raat: harmonium lead, tabla + dholak, qawwali claps, choir swells."""
    tr = Track(bpm, 36, seed=seed)
    rng = tr.rng
    M = "bhairavi" if seed % 2 else "dorian"
    prog = [0, 6, 5, 6]
    for b in range(36):
        c = prog[(b // 2) % 4]
        build = b >= 12
        for i, bol in enumerate(["dha", "ge", "na", "ti", "na", "ke", "dhi", "na"]):
            if b >= 4 and (build or i % 2 == 0):
                tr.hit(dsp.tabla("dha" if bol == "dha" else "na" if bol in ("na", "ti") else "ke" if bol == "ke" else "ge" if bol == "ge" else "dhin", 1.0),
                       b, i * 0.5, 0.45, -0.2, 0.2)
        if build:
            tr.pattern(dsp.clap, "....x.......x..x", b, 0.55, 0.1, 0.35)
            tr.note(lambda f, d: dsp.bass(f, d, "sub"), deg(R, M, c, -2), b, 0, 2, 0.5, 0, 0)
        tr.note(dsp.harmonium, deg(R, M, c, 0), b, 0, 4, 0.4, 0.25, 0.3)
        tr.note(dsp.harmonium, deg(R, M, c + 4, 0), b, 0, 4, 0.3, 0.25, 0.3)
        if b % 4 == 0:
            tr.note(dsp.choir, deg(R, M, c, 0), b, 0, 16, 0.35 if build else 0.25, 0, 0.6)
    for b in range(4, 36, 4):
        m = motif(rng, "slow" if b < 12 else "filmy", span=8)
        play_phrase(tr, dsp.harmonium, m, R, M, b, 1, 1.4, -0.15, 0.3)
        play_phrase(tr, dsp.bansuri, vary(m, rng, "answer"), R, M, b + 2, 1, 0.6, 0.2, 0.5, glide_in=True)
    return tr.render(2.4, 0.32, target=0.13)


STATIONS = {
    "bambaiyya_beats": [lambda: gully(101, 45, 90), lambda: gully(102, 47, 86), lambda: gully(103, 43, 94)],
    "filmy_masala": [lambda: filmy(201, 55, 104, "classic"), lambda: filmy(202, 52, 112, "cabaret"), lambda: filmy(203, 57, 118, "disco")],
    "dhol_dhamaka": [lambda: bhangra(301, 52, 104), lambda: bhangra(302, 55, 108), lambda: bhangra(303, 50, 100)],
    "monsoon_lofi": [lambda: monsoon(401, 50, 74), lambda: monsoon(402, 53, 70), lambda: monsoon(403, 48, 78)],
    "sufi_raat": [lambda: sufi(501, 50, 82), lambda: sufi(502, 52, 76), lambda: sufi(503, 49, 88)],
}
