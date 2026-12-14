#!/usr/bin/env python3
"""Continuity lint for story missions (docs/DIRECTION_RULES.md).

Walks every mission's steps in order and tracks who is on set. Flags:
- an actor used (camera shot, line, teleport, face, seat, escort, drive)
  before being spawned, or after being despawned
- a speaker with a line who isn't on set (except narrator/crowd/player)
- an on-foot goto while story companions spawned next to the player are
  neither escorted nor marked "alone" (companion left behind)
- actors still on set when the mission ends with nobody despawning them
  (warning only: the world clears them, but a scene should close cleanly)
Run: python3 tools/continuity_check.py   (exit 1 on errors)
"""
import json, glob, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ALWAYS = {"player", "sheru", "narrator", "crowd", "_player_vehicle", ""}
errors, warns = [], []


def names(v):
    return [v] if isinstance(v, str) else []


def check(path):
    m = json.load(open(path))
    mid = os.path.basename(path)
    on_set = set()
    cast_on_set = {}   # actor id -> cast id
    near_player = set()   # spawned relative to the player's spawn anchor this scene
    last_player_anchor = None

    def speak(line, where):
        if not isinstance(line, dict) or line.get("via") == "phone":
            return
        who = line.get("speaker", "")
        if who in ALWAYS or who in on_set or who in cast_on_set.values():
            return
        errors.append(f"{mid} {where}: '{who}' speaks but is not in the scene (spawn them or mark the line \"via\": \"phone\")")

    def use(who, where):
        if who in ALWAYS or who.startswith("{"):
            return
        if who not in on_set:
            errors.append(f"{mid} {where}: '{who}' is used but not on set")

    def act(a, where):
        nonlocal last_player_anchor
        if "spawn" in a:
            on_set.add(a["spawn"])
            cast_on_set[a["spawn"]] = a.get("cast", a["spawn"])
            if last_player_anchor and a.get("anchor") == last_player_anchor and a.get("role", "story") == "story":
                near_player.add(a["spawn"])
        if "vehicle" in a:
            on_set.add(a["vehicle"])
        if "despawn" in a:
            if a["despawn"] not in on_set and a["despawn"] not in ALWAYS:
                warns.append(f"{mid} {where}: despawn of '{a['despawn']}' who is not on set")
            on_set.discard(a["despawn"])
            cast_on_set.pop(a["despawn"], None)
            near_player.discard(a["despawn"])
        if "teleport" in a:
            if a["teleport"] in ("player", "sheru"):
                last_player_anchor = a.get("anchor")
                near_player.clear()
            else:
                use(a["teleport"], where)
                near_player.discard(a["teleport"])
        for k in ("seat", "unseat", "drive", "follow", "idle", "glasses"):
            if k in a and isinstance(a[k], str):
                use(a[k], where + f" ({k})")
        if "in" in a:
            use(a["in"], where + " (vehicle)")
        if "actor" in a:
            use(a["actor"], where + " (actor)")
        if "face" in a and "spawn" not in a and isinstance(a["face"], str) and "target" in a:
            use(a["face"], where + " (face)")

    for i, st in enumerate(m.get("steps", [])):
        t = st.get("type", "")
        where = f"step {i} ({t})"
        for a in st.get("do", []):
            act(a, where)
        for b in st.get("beats", []):
            for a in b.get("do", []):
                act(a, where)
            shot = b.get("shot", {})
            for k in ("a", "b"):
                if k in shot:
                    use(shot[k], where + f" shot.{k}")
            speak(b.get("line"), where + " line")
        for ln in st.get("lines", []):
            speak(ln, where + " line")
        for k in ("target", "opponent", "vehicle"):
            if k in st and isinstance(st[k], str) and t not in ("act",):
                use(st[k], where + f" ({k})")
        if t == "goto" and st.get("on_foot"):
            esc = set()
            for e in st.get("escort", []):
                esc.add(e["id"] if isinstance(e, dict) else e)
            left = near_player - esc
            if left and not st.get("alone"):
                errors.append(f"{mid} {where}: companions {sorted(left)} spawned beside Sheru are left behind (add \"escort\" or \"alone\": true)")
            near_player.clear()
    if on_set:
        warns.append(f"{mid}: still on set at the end: {sorted(on_set)}")


for p in sorted(glob.glob(os.path.join(ROOT, "data/missions/*.json"))):
    check(p)
for w in warns:
    print("WARN ", w)
for e in errors:
    print("ERROR", e)
print(f"CONTINUITY missions={len(glob.glob(os.path.join(ROOT, 'data/missions/*.json')))} errors={len(errors)} warnings={len(warns)}")
sys.exit(1 if errors else 0)
