"""Writes the whole original soundtrack: Sheru's aura theme family, place music
and five car-radio stations (3 songs each). Pure synthesis, no samples.

Run:  python3 art_src/music_gen.py <project dir> [only_name_substring]
Writes audio/music/<name>.ogg and audio/radio/<station>_<n>.ogg (stereo, 32 kHz)."""
import os, subprocess, sys
import numpy as np
import soundfile as sf
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "music"))
import dsp
import tracks_theme as T
import tracks_radio as RAD

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
ONLY = sys.argv[2] if len(sys.argv) > 2 else ""

JOBS = {
    "music/sheru_theme": T.sheru_theme,
    "music/sheru_entrance": T.sheru_entrance,
    "music/sheru_slowmo": T.sheru_slowmo,
    "music/boss_win": T.boss_win,
    "music/shop_sitar": T.shop_sitar,
    "music/shop_lofi": T.shop_lofi,
    "music/mall_pop": T.mall_pop,
    "music/auction_hall": T.auction_orchestral,
    "music/chase": T.chase_tension,
    "music/fight": T.fight,
}
for st, songs in RAD.STATIONS.items():
    for i, fn in enumerate(songs):
        JOBS["radio/%s_%d" % (st, i + 1)] = fn


def write_ogg(path, L, R, q=3):
    wav = "/tmp/_music.wav"
    sf.write(wav, np.stack([L, R], 1).astype(np.float32), dsp.SR)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", str(q), path], check=True)


for name, fn in JOBS.items():
    if ONLY and ONLY not in name:
        continue
    L, R = fn()
    # trim trailing silence, short fade out
    n = len(L)
    k = n
    while k > dsp.SR and max(abs(L[k - 1]), abs(R[k - 1])) < 1e-4:
        k -= 1
    L, R = L[:k], R[:k]
    f = min(len(L), dsp.secs(0.05))
    L[-f:] *= np.linspace(1, 0, f)
    R[-f:] *= np.linspace(1, 0, f)
    out = os.path.join(ROOT, "audio", name + ".ogg")
    write_ogg(out, L, R)
    print("%-32s %5.1fs  rms %.3f  peak %.2f" % (name, len(L) / dsp.SR, np.sqrt(np.mean(L ** 2)), np.max(np.abs(L))), flush=True)
