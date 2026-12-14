> Start with `docs/AI_HANDOFF.md` for the complete rules, decisions and plan.

# Handoff notes (Dec 14, 2026; v0.4 status in AI_HANDOFF.md section 8a and MASTER_LIST.md)

## State

- Godot 4.8 project, boots to a main menu over Marine Drive at night, then plays the **Prologue (P0) and Chapter 1 (M01–M08)** end to end.
- `tests/autoplay.tscn` plays P0 → M08 with a bot in about 45 seconds and reports zero script errors or warnings. `tests/test_data.tscn` runs 746 data checks (all pass).
- `tests/screenshots.tscn` (run under `xvfb-run` with `--rendering-driver opengl3`) renders real frames of the menu and prologue. These caught and fixed: an invisible ground mesh (wrong triangle winding), near-black nights, per-pixel static in building windows on mobile GPUs, head-height framing in close-ups, and faces that didn't read on dark characters.

## Dec 14 update: look and feel

- Characters rebuilt with smooth shapes (Sheru later matched to Hiri's reference picture: white lion, long white mane, white suit, layered gold chains, gold-frame shades; see AI_HANDOFF.md) with smooth shapes, faces and cartoon shading with outlines. Each character is merged into ~8 meshes and cached, so spawning costs ~1 ms.
- Real-world vehicle numbers (`tests/vehicle_physics.tscn`): sedan 0-100 km/h 12.2 s, 60-0 braking 17.6 m; truck 29 m; tyre grip budget, skids, body roll/pitch, rain grip.
- Fixed: traffic cars never spawned (grid spacing > spawn radius). `tests/traffic_sim.tscn` now shows ~31 cars averaging ~15 km/h; gridlocked cars out of sight are recycled.
- On foot: human-like acceleration, 3-hit combos, hit-stop, stagger, front-only blocking that costs stamina.
- Character art beyond this needs real models (AI-generated or artist). `CharacterModel` is the only class to replace.

## Not verified yet (needs a human on a phone)

- Real driving and fighting feel: the bot teleports between objectives, so distances, difficulty, traffic density and the 330 s / 420 s mission timers need a playtest.
- Touch controls layout on real screen sizes and notches.
- Frame rate on a 4 GB Android phone (target 30 FPS) and install size (target under 300 MB). A test-signed APK now exports with the "Android APK" preset (see `docs/ANDROID_BUILD.md`), but it has not been run on a phone yet.
- AdMob plugin integration (code path exists; the plugin is not installed). See `docs/ADS.md`.

## Next steps, in order

1. Build an APK and playtest P0 → M08 on a mid-range phone; tune timers, enemy health and car handling.
2. Audio: music, tadban chant sting, SFX, and voice barks (biggest missing "professional" piece).
3. Chapter 2 (M09–M16) as data, ending on the Dog Don boss fight and "47 wala zinda hai" (designed in the story bible).
4. Share cards (one-liner 9:16 image) and the selfie/photo mode from the story bible's viral systems.
5. Replace primitive character art with real low-poly models once the licence for the reel characters is settled; the fallback cast is one config switch.

## Rules carried from the plan

- Original code and assets only; nothing from GTA, Rockstar or the reVC decompilation.
- Part I is melee-only (`WeaponPolicy` blocks firearms, ammo, explosives, projectiles, mounted weapons, including on save load).
- Ads: no interstitials in the first 10 minutes or during missions; rewarded ads optional and capped.
