# Handoff to Antigravity: everything left (Dec 15, 11:40 PM IST)
Hiri: "Give everything to antigravity". The lead (cloud Claude) is handing over all remaining work.
This branch (claude/v0.7-wip) holds all v0.7 work: story v3 P0-M08, Chapter 2 M09-M16 + 74 voice lines,
roads, full map, carjack, boot banner, cutscene lens avoidance, set clearing, smoke/fire, fight_ring/gully_ground.

## Do first
1. Merge claude/v0.7-wip into your agent/antigravity-v09 (or rebase v09 on it). Keep the 6 review fixes.
2. Install Godot 4.8 stable on the Mac (godotengine.org / GitHub releases). Without it nothing can be tested.

## v0.7 finishing
3. Render Ch2 stingers and review the frames: ONLY=M09,M10,M11,M12,M13,M14,M15,M16 SHOTS_DIR=/tmp/st godot --path . res://tests/stingers.tscn
4. Re-render M16 cutscenes (CINE_QA_DIR=/tmp/cq QA_ONLY=M16 godot --path . res://tests/autoplay.tscn) and check: no back-of-head close-ups, nobody blocking the lens.
5. Full QA: bash tools/check_all.sh godot ; python3 tools/continuity_check.py ; bash tools/qa_all.sh godot . All must pass.
6. Version 0.7.0 / code 8 (later 0.8.0 / 0.9.0 for your work) in export_presets.cfg.

## Voices for new lines
7. Every new spoken line needs a voice file. python3 tools/export_voice_script.py, then art_src/voice_gen.py --ids id1,id2
   (Kokoro-82M; Python deps in art_src). NEVER change a locked profile in data/voices.json; never clone a real voice.

## Release
8. Export a universal APK (armeabi-v7a + arm64), release preset "Android APK". If it is over 100 MB, keep it in the
   Mac builds/ folder only, NOT in the PR (Hiri's rule). Sign with Hiri's key, not a debug key, for Play Store.
9. Open one PR to main per version (v0.7, v0.8, v0.9), with a QA summary.
10. Update docs/MASTER_LIST.md and docs/AI_HANDOFF.md, and log everything in CHANGELOG_FOR_CLAUDE.md.

## Rules (still binding)
- Never use or read GTA/Rockstar code or the reVC decompilation. Original work only; fictional brands only.
- Repo is PUBLIC: no Part II spoilers (Sultan identity etc.), no source docx.
- Natural, director-quality Hindi dialogue (Roman script subtitles). Keep Hiri-approved lines.
- Reel followers = Sheru's own count, separate from Chintu's channel.
- Ask Hiri before trade-off decisions (write DECISION FOR HIRI in TO_CLAUDE.md).
