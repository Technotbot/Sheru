"""Voices the v0.6 street barks in data/street_life.json for the four passer-by
voices (ped_m, ped_m2, ped_f, ped_f2), using the same Kokoro pipeline and
post-processing as art_src/voice_gen.py. Files: audio/voice/<voice>/<id>.ogg,
id = <voice>_<md5(roman text)[:8]> (same as Audio.line_id in the game).

  python3 art_src/street_barks_gen.py [--kokoro /root/tts]
"""
import argparse, hashlib, json, os, subprocess, sys, tempfile
import soundfile as sf

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import voice_gen as vg  # noqa: E402

# Locked passer-by profiles (new in v0.6; never change once shipped).
PEDS = {
    "ped_m":  {"mix": {"hm_psi": 0.6, "am_michael": 0.4}, "speed": 1.05, "pitch": 1.0, "fx": []},
    "ped_m2": {"mix": {"hm_omega": 0.7, "am_adam": 0.3}, "speed": 1.0, "pitch": 0.94, "fx": ["warm"]},
    "ped_f":  {"mix": {"hf_alpha": 0.7, "af_bella": 0.3}, "speed": 1.05, "pitch": 1.03, "fx": []},
    "ped_f2": {"mix": {"hf_beta": 0.8, "af_nicole": 0.2}, "speed": 1.0, "pitch": 0.98, "fx": []},
}
# Shopkeepers (v0.6 stores), locked too.
KEEPERS = {
    "shop_pappu":   {"mix": {"hm_omega": 0.6, "am_santa": 0.4}, "speed": 1.0, "pitch": 0.95, "fx": ["warm"]},
    "shop_chemist": {"mix": {"hm_psi": 0.7, "bm_daniel": 0.3}, "speed": 0.98, "pitch": 1.02, "fx": []},
    "shop_irani":   {"mix": {"hm_omega": 0.6, "bm_george": 0.4}, "speed": 0.9, "pitch": 0.9, "fx": ["warm", "room"]},
    "shop_style":   {"mix": {"hf_alpha": 0.6, "af_heart": 0.4}, "speed": 1.08, "pitch": 1.04, "fx": ["bright"]},
}
MOODS = {"carjack_fight": "angry", "carjack_flee": "surprised", "carjack_shout": "angry", "carjack_call": "angry", "rain": "surprised", "crash": "surprised", "near_miss": "angry", "fight": "surprised",
         "police_call": "angry", "chat": "happy", "phone_call": "neutral", "fan": "happy"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--kokoro", default="/root/tts")
    ap.add_argument("--shops-only", action="store_true")
    ap.add_argument("--kinds", default="", help="comma list of bark kinds to (re)make; skips shops")
    a = ap.parse_args()
    from kokoro_onnx import Kokoro
    k = Kokoro(os.path.join(a.kokoro, "kokoro-v1.0.onnx"), os.path.join(a.kokoro, "voices-v1.0.bin"))
    barks = json.load(open(os.path.join(vg.ROOT, "data/street_life.json")))["barks"]
    n = 0
    for vid, prof in (PEDS.items() if "--shops-only" not in sys.argv else []):
        fem = vid.startswith("ped_f")
        for kind, lst in barks.items():
            if a.kinds and kind not in a.kinds.split(","):
                continue
            for b in lst:
                roman = b.get("f", b["t"]) if fem else b["t"]
                hi = b.get("hi_f", b["hi"]) if fem else b["hi"]
                lid = "%s_%s" % (vid, hashlib.md5(roman.encode()).hexdigest()[:8])
                out = os.path.join(vg.ROOT, "audio", "voice", vid, lid + ".ogg")
                os.makedirs(os.path.dirname(out), exist_ok=True)
                audio = vg.render(k, hi, prof, MOODS.get(kind, "neutral"))
                with tempfile.TemporaryDirectory() as td:
                    w = os.path.join(td, "v.wav")
                    sf.write(w, audio, vg.SR)
                    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "3", out], check=True)
                n += 1
    shops = {} if a.kinds else json.load(open(os.path.join(vg.ROOT, "data/shops.json"))).get("stores", {})
    for sid, st in shops.items():
        vid = st["keeper"]
        prof = KEEPERS[vid]
        for kind, lst in st.get("lines", {}).items():
            for b in lst:
                lid = "%s_%s" % (vid, hashlib.md5(b["t"].encode()).hexdigest()[:8])
                out = os.path.join(vg.ROOT, "audio", "voice", vid, lid + ".ogg")
                os.makedirs(os.path.dirname(out), exist_ok=True)
                audio = vg.render(k, b["hi"], prof, "happy" if kind in ("greet", "buy") else "neutral")
                with tempfile.TemporaryDirectory() as td:
                    w = os.path.join(td, "v.wav")
                    sf.write(w, audio, vg.SR)
                    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "3", out], check=True)
                n += 1
    print("barks + shop lines made:", n)


if __name__ == "__main__":
    main()
