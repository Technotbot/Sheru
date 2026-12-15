# T5 (Codex): Shot lint tool

## Files you may edit
- New file: tools/shot_lint.py.
- tools/qa_all.sh: add one step right after step 2, named "2b. shot lint".

## What the checker does
Write a Python 3 checker (standard library only) over data/missions/*.json. For every cutscene beat it reports:

**Errors**
- A shot's "a" or "b" actor id was never spawned before that beat in the mission.
  - player and sheru always exist.
  - Vehicle ids from "vehicle" actions count as spawned.
  - A "despawn" removes the id.
- A line's speaker is not spawned and not "via": "phone".
  - narrator, crowd, player and sheru are always fine.
  - Speaker ids can differ from actor ids. Treat a speaker as present if any spawned actor has that id, or a "cast" equal to it.

**Warnings**
- A two_shot whose two actors' spawn positions are over 14 m apart.
  - Position = anchor position from data/world/anchors.json plus the offset [x, z].
  - Use the anchor position for on_footpath and beside_vehicle spawns.
- low_hero on an actor whose last pose is knocked or sit.
- Three or more identical shot types in a row.
- A closeup or medium of an NPC with no "face" action targeting it, and no spawn with "face", earlier in the mission.

## Output
- One line per finding, in the style of tools/continuity_check.py, e.g. `ERROR m12_x.json step 8 beat 1: ...`.
- Last line: `SHOTLINT missions=N errors=E warnings=W`.
- Exit code 1 only when there are errors.

## Done when
- `python3 tools/shot_lint.py` runs on the current data.
- REPORT.md pastes the summary line and the first 20 findings.
