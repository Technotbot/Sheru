# T3 (Antigravity): Director's pass on P0 and M01-M08

## Files you may edit
data/missions/p0_billion_trillion.json and data/missions/m01_*.json to m08_*.json. No other files.

## Goal
Every cutscene should read like a film director staged it. For each scene:

**Shots**
- Vary shot sizes: open on a wide or establishing shot, then use medium, two_shot, over_shoulder and closeup.
- Use over_shoulder for confrontations.
- Use two_shot only when both people stand within 10 m of each other.
- No low_hero on distant, knocked or sitting characters.
- Before a closeup or medium of an NPC, make them face the player first: `{"face": "ID", "target": "player"}` in an earlier beat's "do".

**People on set**
- Keep the entourage and companions in frame. Never leave a companion behind.
- Crowds react with pose cheer or phone_video. Phones need `{"hold": "phone", "actor": "ID"}`.

**Performance**
- Add mood and gesture keys on lines.
- Gestures: point, open_arms, cross_arms, nod, head_down, hand_heart, wipe_tears, shake_head, wave, count, scratch_head, lean_in, beckon, palm_up, tilt.
- Moods: angry, sad, happy, surprised, smug, neutral.

**Atmosphere**
- Add music cues on big moments: `{"score": "..."}`, `{"music_sting": "..."}`. Use cue names that already appear in the missions.
- Set light with "hour" and "weather" where the scene needs it.

## References
- Shot types and options: world/cutscene_player.gd, function _set_shot.
- Action keys: world/world.gd, function run_action.
- Style: copy data/missions/m09-m16, which already use these.

## Limits
- Do not change story events or remove lines.
- Small line rewrites for natural Hindi are allowed; list each one in REPORT.md.

## Done when
- All 9 files pass `python3 -m json.tool`.
- REPORT.md lists the changes per mission.
