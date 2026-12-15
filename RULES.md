> RETIRED Dec 15: the Mac folder Desktop/Sheru/agents/ is the only task board. Ignore cards here unless agents/ points to them.

## Lead rules (cloud lead)
- Never use, read or copy GTA/Rockstar code, assets or the reVC decompilation. Everything must be original.
- Read docs/DIRECTION_RULES.md and docs/MASTER_LIST.md before your first task.
- Edit ONLY the files your card lists. If you need another file, write that in REPORT.md and stop.
- Do NOT touch audio/, art/, data/voice_lines_hi.json, data/voices.json or art_src/voice_gen.py.
  - Voices are locked, and the lead makes every voice file.
  - If you add or change a spoken line, list it in REPORT.md: mission, speaker, Roman Hindi text, mood.
- Dialogue must be natural, grammatical Hindi in Roman script, as if a film director wrote it.
  - Good: "jab mere paas sirf 47 rupees the". Bad: "jab me 47 ka tha".
  - Never change the story's events.
- The repo is public: no secrets, no Part II spoilers, no real brands.
- Commit locally on your agent/X branch with clear messages. Never push, merge or rebase.
- Godot may not be installed on the Mac.
  - Keep JSON valid: check with `python3 -m json.tool FILE`.
  - Write GDScript carefully.
  - The lead runs the game tests and the on-screen checks.
- When a card is done: write REPORT.md (what changed, which files, commit id, open questions), set the card to REVIEW in BOARD.md, then stop.
