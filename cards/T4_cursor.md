# T4 (Cursor): Director's pass on M09-M16

## Files you may edit
data/missions/m09_*.json to m16_*.json. No other files.

## Goal
Apply the same director's pass rules as card T3 (in agents/antigravity/INBOX.md or this branch's cards/T3_antigravity.md) to the 8 Chapter 2 episodes.

## Also check
- Every cutscene "speaker" is spawned in that mission before the line, or the line has "via": "phone".
  - narrator, crowd, player and sheru are always fine.
- Every shot "a" and "b" id was spawned earlier in the mission.
- Do not change the stinger/teaser/recap story beats. Polishing the wording is fine; list it in REPORT.md.

## Done when
- All 8 files pass `python3 -m json.tool`.
- REPORT.md lists the changes per mission.
