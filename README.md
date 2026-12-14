# Sheru Bhai: Mumbai Origins

An original open-world Mumbai street story for Android, built with **Godot 4.8** (GDScript, Mobile renderer, Jolt physics).
Part I, *Sadak Se Izzat Tak*: Sheru starts with ₹47 and rises from the street. The game is melee-only in Part I.

Story bible: https://claude.ai/artifact/TcsxmB9xUzuTSAYnAX9LdL
Technical plan: https://claude.ai/artifact/83LhwuKxmiMu15fTkkcozM

> This is an original codebase. Do not copy code, assets, maps or names from any other game.

## Run it

1. Install Godot 4.8 (standard build, not .NET).
2. Open `project.godot` in the editor and press **F5**. On the first open, the editor imports the project.
3. Controls on desktop: WASD move, Shift sprint, Space jump/handbrake, J/LMB punch, K/RMB heavy, L block, F enter/exit vehicle, E interact, T start a job, G chashma move, M map, Esc pause, Enter skip a line.
   Touch controls turn on automatically on phones (Settings → Touch controls to force them on).

## What's in the build

| Area | Where |
|---|---|
| Autoload systems (state, economy, clock, wanted, missions, jobs, save, ads, analytics) | `autoload/` |
| Player, NPCs, vehicles, traffic and police drivers, procedural animal characters | `actors/` |
| City generator, road graph, camera, cutscene director, interiors, markers | `world/` |
| Mission runner (one function per step type) | `missions/mission_runner.gd` |
| HUD, minimap, touch controls, UI kit | `ui/` |
| Main menu, pause, settings | `scenes/main.gd` |
| All content: cast, zones, vehicles, items, jobs, anchors, missions | `data/` |
| Headless tests | `tests/` |

Story content shipped: **Prologue P0 "Billion Trillion Ghop Ghop" + Chapter 1 (M01–M08)**. M09–M16 are designed in the story bible and are the next content drop.

## Tests (headless)

```bash
godot --headless --path . --import                      # first time only: builds the class cache
tools/check_all.sh                                      # parse-check every script
godot --headless --path . res://tests/test_data.tscn    # 700+ data checks (missions, anchors, cast, saves, weapon lock)
godot --headless --path . res://tests/autoplay.tscn     # bot plays P0 → M08 (mini-games auto-win)
godot --headless --path . res://tests/smoke_city.tscn   # city build timing
```

## Docs

- `docs/CONTENT_GUIDE.md`: add missions, cutscenes, zones, vehicles, content packs; swap the cast
- `docs/ANDROID_BUILD.md`: export an AAB for Play Store
- `docs/ADS.md`: AdMob setup and ad rules
- `docs/AI_HANDOFF.md`: **start here** — every rule, decision and the future plan

## Known placeholders

- The map is a procedural stand-in for Fort → Sion (positions are approximate). `tools/osm_pipeline.md` describes how to replace it with OpenStreetMap data.
- Characters and vehicles are built from primitive shapes in code. Real art can replace `CharacterModel` / `VehicleModel` without touching game logic.
- No audio yet (music, voice, SFX hooks are next).
- The reel characters' licence is not settled. `data/config.json → active_cast_set` switches to the original fallback cast.
