#!/usr/bin/env python3
"""Exports the voice-recording script for actors: every spoken line in the
missions, with its line id, character, mood and the file name the game looks
for (audio/voice/<cast id>/<line id>.ogg). Also writes docs/VOICE_GUIDE.md
from data/voices.json.  Usage: python3 tools/export_voice_script.py
"""
import csv, glob, hashlib, json, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
voices = json.load(open(os.path.join(ROOT, "data/voices.json")))
chars = voices["characters"]


def lid(speaker, text):
    return "%s_%s" % (speaker, hashlib.md5(text.encode("utf-8")).hexdigest()[:8])


def mood_of(t):
    t = t.lower().strip()
    if any(w in t for w in ("haha", "hehe", "wah", "mast", "badhai")):
        return "happy"
    if any(w in t for w in ("saala", "kutt", "maar", "bhaag", "chup", "khabardar", "himmat")):
        return "angry"
    if t.endswith("?!") or t.endswith("!?"):
        return "surprised"
    if t.endswith("!"):
        return "happy"
    if t.endswith("..."):
        return "sad"
    return "neutral"


rows, seen = [], set()


def add(mission, speaker, text, mood=None):
    if not speaker or not text or speaker in ("narrator", "crowd"):
        return
    i = lid(speaker, text)
    if i in seen:
        return
    seen.add(i)
    rows.append({"mission": mission, "character": speaker, "line_id": i, "mood": mood or mood_of(text), "text": text,
                 "file": "audio/voice/%s/%s.ogg" % (speaker, i)})


def walk(mission, x):
    if isinstance(x, dict):
        ln = x.get("line")
        if isinstance(ln, dict):
            add(mission, ln.get("speaker"), ln.get("text"), ln.get("mood"))
        if x.get("type") == "boli":
            for r in x.get("rounds", []):
                add(mission, r.get("rival"), r.get("rival_line"), "smug")
                for o in r.get("options", []):
                    add(mission, "sheru", o, "smug")
                for rx in r.get("reactions", []):
                    add(mission, rx.get("speaker"), rx.get("text"))
        for k, v in x.items():
            if k != "line":
                walk(mission, v)
    elif isinstance(x, list):
        for v in x:
            walk(mission, v)


for f in sorted(glob.glob(os.path.join(ROOT, "data/missions/*.json"))):
    walk(os.path.basename(f)[:-5], json.load(open(f)))

out_dir = os.path.join(ROOT, "docs/voice")
os.makedirs(out_dir, exist_ok=True)
with open(os.path.join(out_dir, "recording_script.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=["mission", "character", "line_id", "mood", "text", "file"])
    w.writeheader()
    w.writerows(rows)

by = {}
for r in rows:
    by.setdefault(r["character"], 0)
    by[r["character"]] += 1
md = ["# Voice guide", "", "Generated from `data/voices.json` by `tools/export_voice_script.py`. Every line a character speaks follows their brief, so each voice stays the same all game.", "",
      "Recorded lines go in `audio/voice/<cast id>/<line id>.ogg` (mono, 44.1 kHz, Ogg Vorbis). Until a line is recorded, the game plays the character's babble voice (timbre, pitch and rate below). The full line list is in `docs/voice/recording_script.csv`.", "",
      "**Consent rule:** no voice is cloned or imitated from a real person. The reel voice can only be used if its voice artist agrees in writing.", ""]
for cid, v in chars.items():
    md.append("## %s (`%s`), %d lines" % (cid.replace("_", " ").title(), cid, by.get(cid, 0)))
    md.append("")
    md.append(v.get("brief", ""))
    md.append("")
    if v.get("signature"):
        md.append("- Signature: " + "; ".join(v["signature"]))
    if v.get("never"):
        md.append("- Never: " + "; ".join(v["never"]))
    if v.get("sample"):
        md.append("- Sample: \"%s\"" % v["sample"])
    if v.get("casting"):
        md.append("- Casting: " + v["casting"])
    md.append("- Placeholder voice: timbre `%s`, pitch %.2f, %.1f syllables/s" % (v.get("timbre"), v.get("pitch", 1), v.get("rate", 9)))
    md.append("")
open(os.path.join(ROOT, "docs/VOICE_GUIDE.md"), "w", encoding="utf-8").write("\n".join(md))
print("lines:", len(rows), "characters:", len(by))
