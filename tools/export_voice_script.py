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
    if text.startswith("(") and text.endswith(")"):
        return   # a stage direction, not a spoken line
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
        # say-step "lines" arrays, branch tables and other {speaker, text} entries
        if isinstance(x.get("speaker"), str) and isinstance(x.get("text"), str):
            add(mission, x.get("speaker"), x.get("text"), x.get("mood"))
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
# story v3: Abba's cassettes
walk("tapes", json.load(open(os.path.join(ROOT, "data/tapes.json"))))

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
      "Every spoken line ships as a real voice file in `audio/voice/<cast id>/<line id>.ogg` (mono Ogg Vorbis). The full line list is in `docs/voice/recording_script.csv`; the Hindi (Devanagari) text each line is spoken from is in `data/voice_lines_hi.json`.", "",
      "## How the voices are made (locked)", "",
      "All voices come from **Kokoro-82M v1.0** (Apache-2.0 open-licence text-to-speech) run by `art_src/voice_gen.py`. Each character has a locked profile below: a fixed blend of the model's built-in voices, a speed, a pitch shift and an effects chain. Same profile + same text = the same voice in every future release, so never change a locked profile; add new lines with it instead.", "",
      "- Make or remake lines: `python3 art_src/voice_gen.py --only sheru,meera --check` (`--check` runs speech recognition on every line and lists any that came out unclear).",
      "- A `...` in a line becomes a real pause (Sheru's dramatic beat); each spoken chunk ends with a danda so short words don't get a stray vowel.",
      "- In game, subtitles, cutscene beats and the boli wait for the voice clip to finish, and music and ambience dip under speech.",
      "- A studio recording can replace any line later: same file name, same folder.", "",
      "**Consent rule:** no voice is cloned or imitated from a real person. The reel voice can only be used if its voice artist agrees in writing.", ""]
chars_default = voices.get("default", {})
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
    t = v.get("tts") or chars_default.get("tts")
    if t:
        mix = " + ".join("%s %.0f%%" % (k, w * 100) for k, w in t.get("mix", {}).items())
        md.append("- **Locked voice:** %s; blend %s; speed %.2f; pitch x%.2f; effects %s" % (
            t.get("model", "Kokoro"), mix, t.get("speed", 1.0), t.get("pitch", 1.0), ", ".join(t.get("fx", [])) or "none"))
    md.append("")
open(os.path.join(ROOT, "docs/VOICE_GUIDE.md"), "w", encoding="utf-8").write("\n".join(md))
print("lines:", len(rows), "characters:", len(by))
