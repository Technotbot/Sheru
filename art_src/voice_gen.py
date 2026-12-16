"""Generates every character's spoken lines: audio/voice/<cast id>/<line id>.ogg.

All voices are synthetic and owned by the game: Kokoro-82M (Apache-2.0) Hindi
voices, blended and reshaped per character so each one has a distinct,
locked sound. No real person's voice is cloned or imitated.

The locked settings for every character live in data/voices.json under "tts"
(base voice, blend, speed, pitch, effects); docs/VOICE_GUIDE.md shows them.
Same settings + same text = the same voice in every future release.

Text comes from data/voice_lines_hi.json (Devanagari, which the Hindi
phonemizer reads cleanly), keyed by the line ids in
docs/voice/recording_script.csv. With --check, each line is transcribed by
faster-whisper and compared with the script, so unclear lines are caught.

Usage:
  python3 art_src/voice_gen.py [--only sheru,meera] [--check] [--lock] [--kokoro DIR]
  --lock writes the profiles below into data/voices.json
"""
import argparse
import csv, difflib, json, os, re, subprocess, tempfile, unicodedata
import numpy as np
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SR = 32000

# Locked voice profiles. base/mix: Kokoro voices and weights (Hindi voices
# carry the accent; a little of another voice changes the timbre). speed:
# speaking rate. pitch: pitch factor (formants move with it, so a lower
# pitch also sounds like a bigger body). fx: post-processing chain.
PROFILES = {
    "sheru":       {"mix": {"hm_omega": 0.8, "am_onyx": 0.2}, "speed": 0.86, "pitch": 0.89, "fx": ["warm", "room"]},
    "abba":        {"mix": {"hm_omega": 0.75, "bm_george": 0.25}, "speed": 0.9, "pitch": 0.93, "fx": ["warm", "memory"]},
    "panther":     {"mix": {"hm_psi": 0.65, "am_onyx": 0.35}, "speed": 0.82, "pitch": 0.82, "fx": ["warm"]},
    "sandu":       {"mix": {"hm_psi": 0.85, "am_puck": 0.15}, "speed": 1.1, "pitch": 0.97, "fx": ["bright"]},
    "chintu":      {"mix": {"hm_psi": 1.0}, "speed": 1.18, "pitch": 1.17, "fx": ["bright"]},
    "raja":        {"mix": {"hm_psi": 0.7, "am_michael": 0.3}, "speed": 1.0, "pitch": 0.97, "fx": []},
    "meera":       {"mix": {"hf_alpha": 1.0}, "speed": 1.0, "pitch": 1.0, "fx": ["room"]},
    "asha_tai":    {"mix": {"hf_beta": 0.85, "af_sarah": 0.15}, "speed": 1.0, "pitch": 0.9, "fx": []},
    "gajju":       {"mix": {"hm_omega": 0.7, "am_santa": 0.3}, "speed": 0.86, "pitch": 0.88, "fx": ["raspy"]},
    "dog_don":     {"mix": {"hm_psi": 0.7, "am_fenrir": 0.3}, "speed": 1.12, "pitch": 1.0, "fx": ["bright"]},
    "dholu":       {"mix": {"hm_omega": 0.7, "am_fenrir": 0.3}, "speed": 0.86, "pitch": 0.8, "fx": ["warm"]},
    "kala_don":    {"mix": {"hm_omega": 0.75, "bm_lewis": 0.25}, "speed": 0.9, "pitch": 0.9, "fx": ["velvet", "room"]},
    "fox_seth":    {"mix": {"hm_psi": 0.7, "bm_fable": 0.3}, "speed": 1.04, "pitch": 1.06, "fx": ["nasal", "room"]},
    "bagha":       {"mix": {"hm_psi": 0.7, "am_echo": 0.3}, "speed": 0.95, "pitch": 0.9, "fx": ["hiss"]},
    "sultan":      {"mix": {"hm_omega": 1.0}, "speed": 0.8, "pitch": 0.74, "fx": ["mask", "hall"]},
    "boli_master": {"mix": {"hm_psi": 0.8, "am_puck": 0.2}, "speed": 1.1, "pitch": 1.05, "fx": ["bright", "hall"]},
    "bhainsa":     {"mix": {"hm_omega": 0.7, "am_onyx": 0.3}, "speed": 0.85, "pitch": 0.78, "fx": ["warm"]},
    "tigu":        {"mix": {"hm_psi": 1.0}, "speed": 1.12, "pitch": 1.08, "fx": ["bright"]},
    "landlord":    {"mix": {"hm_psi": 1.0}, "speed": 1.0, "pitch": 1.12, "fx": ["nasal"]},
    "shopkeeper":  {"mix": {"hm_omega": 0.6, "hm_psi": 0.4}, "speed": 0.98, "pitch": 0.95, "fx": []},
    "officer":     {"mix": {"hm_psi": 0.6, "am_adam": 0.4}, "speed": 0.92, "pitch": 0.92, "fx": []},
    "chota_sheru": {"mix": {"hf_alpha": 1.0}, "speed": 1.04, "pitch": 1.25, "fx": []},
    "goon":        {"mix": {"hm_psi": 0.8, "am_eric": 0.2}, "speed": 1.05, "pitch": 0.93, "fx": []},
    "stranded":    {"mix": {"hm_omega": 0.5, "hm_psi": 0.5}, "speed": 1.02, "pitch": 1.0, "fx": []},
    # minor speakers (v0.7): the passer-by voices from street_barks_gen.py
    "passenger":   {"mix": {"hm_psi": 0.6, "am_michael": 0.4}, "speed": 1.05, "pitch": 1.0, "fx": []},
    "customer":    {"mix": {"hm_omega": 0.7, "am_adam": 0.3}, "speed": 1.0, "pitch": 0.94, "fx": ["warm"]},
    "town_5":      {"mix": {"hf_alpha": 0.7, "af_bella": 0.3}, "speed": 1.05, "pitch": 1.03, "fx": []},
    "town_9":      {"mix": {"hf_beta": 0.8, "af_nicole": 0.2}, "speed": 1.0, "pitch": 0.98, "fx": []},
    # story v3 (v0.7): Ammi, the man in the back seat, Abba on cassette
    "ammi":        {"mix": {"hf_beta": 0.7, "hf_alpha": 0.3}, "speed": 0.86, "pitch": 0.87, "fx": ["room", "warm"]},
    "back_seat":   {"mix": {"hm_omega": 0.6, "bm_lewis": 0.4}, "speed": 0.84, "pitch": 0.84, "fx": ["velvet"]},
    "abba_tape":   {"mix": {"hm_omega": 0.75, "bm_george": 0.25}, "speed": 0.9, "pitch": 0.93, "fx": ["warm", "tape"]},
    # Chapter 2 (v0.7): minor speakers
    "town_1":      {"mix": {"hm_psi": 1.0}, "speed": 1.1, "pitch": 1.2, "fx": ["bright"]},
    "town_2":      {"mix": {"hm_psi": 0.7, "am_puck": 0.3}, "speed": 1.12, "pitch": 1.02, "fx": ["bright", "hall"]},
    "town_7":      {"mix": {"hm_psi": 0.7, "bm_fable": 0.3}, "speed": 0.98, "pitch": 1.04, "fx": ["nasal"]},
    "town_8":      {"mix": {"hm_omega": 0.7, "am_eric": 0.3}, "speed": 1.08, "pitch": 0.92, "fx": []},
    "rich_guest":  {"mix": {"hm_omega": 0.6, "bm_daniel": 0.4}, "speed": 0.98, "pitch": 0.9, "fx": []},
    "_default":    {"mix": {"hm_omega": 0.5, "hm_psi": 0.5}, "speed": 1.0, "pitch": 1.0, "fx": []},
}

MOOD = {  # acting on top of the locked voice (v0.9: stronger, Hiri found Ch1 flat)
    "angry": {"speed": 1.1, "pitch": 0.99, "gain": 1.2, "af": "equalizer=f=2500:t=q:w=1:g=3"},
    "sad": {"speed": 0.86, "pitch": 0.97, "gain": 0.85, "af": "equalizer=f=3500:t=q:w=1.5:g=-3"},
    "happy": {"speed": 1.07, "pitch": 1.03, "af": "equalizer=f=3000:t=q:w=1.2:g=1.5"},
    "surprised": {"speed": 1.08, "pitch": 1.05, "gain": 1.1},
    "smug": {"speed": 0.94, "pitch": 0.99},
    "calm": {"speed": 0.95, "pitch": 1.0, "gain": 0.92},
}

FX = {
    "warm": "equalizer=f=140:t=q:w=1:g=3,equalizer=f=3500:t=q:w=1.5:g=-1.5",
    "bright": "equalizer=f=3000:t=q:w=1.2:g=2",
    "velvet": "equalizer=f=200:t=q:w=1:g=2,lowpass=f=7000",
    "nasal": "equalizer=f=1200:t=q:w=0.8:g=5,highpass=f=180",
    "raspy": "equalizer=f=2500:t=q:w=1:g=3,acrusher=bits=12:mix=0.08",
    "hiss": "equalizer=f=6000:t=q:w=1:g=4",
    "mask": "lowpass=f=2800,highpass=f=120,chorus=0.6:0.8:40:0.3:0.25:2",
    "room": "aecho=0.8:0.6:28|47:0.14|0.09",
    "hall": "aecho=0.8:0.7:60|110|170:0.22|0.14|0.08",
    "tape": "highpass=f=260,lowpass=f=4200,acrusher=bits=13:mix=0.06",
    "memory": "aecho=0.8:0.7:80|160:0.25|0.15,lowpass=f=6000",
}


def norm(t):
    """Skeleton of Devanagari text for loose comparison: no matras/nukta/punctuation."""
    t = unicodedata.normalize("NFD", t)
    out = []
    for ch in t:
        cat = unicodedata.category(ch)
        if cat.startswith("M") or cat.startswith("P") or ch in "?!.,-'\"…":
            continue
        out.append(ch)
    return re.sub(r"\s+", "", "".join(out))


def voice_vector(k, mix):
    v = None
    for name, w in mix.items():
        vec = k.get_voice_style(name) * w
        v = vec if v is None else v + vec
    return v


PAUSE_S = 0.38  # the "..." beat: Sheru's dramatic pause, rendered as real silence


def prep(text):
    """Split a line on "..." into spoken chunks. Kokoro reads a full stop on a short
    chunk as an extra vowel, so each chunk ends with a danda (or keeps its ?/!)."""
    t = text.replace("\u2026", "...").strip()
    chunks = []
    for c in re.split(r"\.{2,}", t):
        c = c.strip(" ,")
        if not c:
            continue
        if not re.search(r"\w", c):  # "अब्बा...?" -> the ? belongs to the word before
            if chunks:
                chunks[-1] = chunks[-1].rstrip("\u0964") + c.strip()
            continue
        c = re.sub(r"\.(\s|$)", "\u0964\\1", c).strip()
        if not re.search(r"[\u0964?!]$", c):
            c += "\u0964"
        chunks.append(c)
    return chunks or [t]


EXCLAIM_SPEED = 1.05   # an exclamation is said a touch quicker...
EXCLAIM_GAIN = 1.35    # ...and louder, so "!" lines sound shouted, not read out
BEAT_S = {"!": 0.2, "?": 0.2, "\u0964": 0.14}  # breath between sentences inside a chunk


def sentences(chunk):
    """Split a chunk into sentences at ! ? or danda followed by more words, so each one
    gets its own intonation and a breath before the next (v0.9 naturalness pass)."""
    chunk = re.sub(r"\?!|!\?", "?!", re.sub(r"!{2,}", "!", chunk))
    parts = re.findall(r"[^!?\u0964]+(?:\?!|[!?\u0964]*)", chunk)
    return [p.strip() for p in parts if re.search(r"\w", p)] or [chunk]


def render(k, text, prof, mood):
    m = MOOD.get(mood, {"speed": 1.0, "pitch": 1.0})
    style = voice_vector(k, prof["mix"])
    parts, sr = [], 24000
    base = float(prof["speed"]) * m["speed"]
    for i, chunk in enumerate(prep(text)):
        if i:
            parts.append(np.zeros(int(sr * PAUSE_S), np.float32))
        for j, sent in enumerate(sentences(chunk)):
            loud = sent.endswith("!")
            if sent.endswith("?!"):
                sent = sent[:-1]   # say it as a question, but shouted
            w, sr = k.create(sent, voice=style, speed=base * (EXCLAIM_SPEED if loud else 1.0), lang="hi")
            w = np.asarray(w, np.float32) * (EXCLAIM_GAIN if loud else 1.0) * m.get("gain", 1.0)
            if j:
                parts.append(np.zeros(int(sr * BEAT_S.get(prev[-1:], 0.12)), np.float32))
            parts.append(w)
            prev = sent
    wav = np.concatenate(parts)
    pitch = float(prof["pitch"]) * m["pitch"]
    chain = [f"rubberband=pitch={pitch:.3f}"] if abs(pitch - 1.0) > 0.005 else []
    chain += ["highpass=f=70"] + [FX[f] for f in prof.get("fx", [])] + ([m["af"]] if m.get("af") else [])
    chain += ["acompressor=threshold=-20dB:ratio=3:attack=5:release=90", "loudnorm=I=-18:TP=-2:LRA=9"]
    with tempfile.TemporaryDirectory() as td:
        a, b = os.path.join(td, "a.wav"), os.path.join(td, "b.wav")
        lead = np.zeros(int(sr * 0.06), np.float32)
        sf.write(a, np.concatenate([lead, np.asarray(wav, np.float32), np.zeros(int(sr * 0.25), np.float32)]), sr)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", a, "-af", ",".join(chain),
                        "-ar", str(SR), "-ac", "1", b], check=True)
        out, _ = sf.read(b, dtype="float32")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--ids", default="", help="comma list of line ids to (re)make")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--lock", action="store_true")
    ap.add_argument("--kokoro", default="/root/tts")
    a = ap.parse_args()

    if a.lock:
        p = os.path.join(ROOT, "data/voices.json")
        d = json.load(open(p))
        for cid, ch in d["characters"].items():
            prof = PROFILES.get(cid)
            if prof and cid not in ("crowd", "narrator"):
                ch["tts"] = {"model": "Kokoro-82M v1.0 (Apache-2.0)", **prof}
        d["default"]["tts"] = {"model": "Kokoro-82M v1.0 (Apache-2.0)", **PROFILES["_default"]}
        json.dump(d, open(p, "w"), indent=1, ensure_ascii=False)
        open(p, "a").write("\n")
        print("locked profiles into data/voices.json")

    from kokoro_onnx import Kokoro
    k = Kokoro(os.path.join(a.kokoro, "kokoro-v1.0.onnx"), os.path.join(a.kokoro, "voices-v1.0.bin"))
    hi = json.load(open(os.path.join(ROOT, "data/voice_lines_hi.json")))["lines"]
    rows = list(csv.DictReader(open(os.path.join(ROOT, "docs/voice/recording_script.csv"))))
    only = set(x for x in a.only.split(",") if x)
    asr = None
    if a.check:
        from faster_whisper import WhisperModel
        from scipy.signal import resample_poly
        asr = WhisperModel("small", device="cpu", compute_type="int8")
    report, made, missing = [], 0, []
    for r in rows:
        cid, lid = r["character"], r["line_id"]
        if only and cid not in only:
            continue
        if a.ids and lid not in a.ids.split(","):
            continue
        text = hi.get(lid)
        if not text:
            missing.append(lid)
            continue
        prof = PROFILES.get(cid, PROFILES["_default"])
        audio = render(k, text, prof, r["mood"])
        out = os.path.join(ROOT, "audio", "voice", cid, lid + ".ogg")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        with tempfile.TemporaryDirectory() as td:
            w = os.path.join(td, "v.wav")
            sf.write(w, audio, SR)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "4", out], check=True)
        made += 1
        line = f"{lid}\t{len(audio) / SR:.1f}s"
        if asr is not None:
            a16 = resample_poly(audio, 1, 2).astype(np.float32)
            segs, _ = asr.transcribe(a16, language="hi", beam_size=5)
            heard = " ".join(s.text for s in segs).strip()
            score = difflib.SequenceMatcher(None, norm(text), norm(heard)).ratio()
            line += f"\t{score:.2f}\t{heard}"
            report.append((score, lid, text, heard))
        print(line, flush=True)
    if report:
        bad = sorted(x for x in report if x[0] < 0.6)
        print(f"\nASR: {len(report)} lines, mean {np.mean([x[0] for x in report]):.2f}, below 0.6: {len(bad)}")
        for s, lid, t, h in bad:
            print(f"  {s:.2f} {lid}: {t}  ->  {h}")
    print(f"made {made}, missing text {len(missing)} {missing}")


if __name__ == "__main__":
    main()
