# Role: Bug Hunter
Hunt for:
- script errors and null references;
- missions that soft-lock;
- actors spawned inside buildings or on roads;
- props or characters floating, sinking or vanishing;
- unfinished map areas (empty plots, holes, missing collision);
- AI behaving oddly (cars stuck, people walking into walls);
- save/load breaks;
- buttons that don't respond to touch.

Method:
- If Godot 4.8 is installed: run `godot --headless --path . --import`, `bash tools/check_all.sh godot`, `python3 tools/continuity_check.py`, `python3 tools/shot_lint.py` (if present), and the tests in tools/qa_all.sh.
- Without Godot: read the code and the mission JSON carefully.

Fix only within the files your card allows. Report everything else with file:line and the steps to reproduce.
