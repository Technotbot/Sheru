# Sheru Bhai: Mumbai Origins — complete handoff for the next developer or AI

Written Dec 14, 2026 by the Claude session that built this codebase. Read this file first. It contains every
standing rule, every decision made with the owner (Hiri), how the code is organised, how to run, test and export it,
what is finished, what is not verified, and the plan for what comes next.

Companion files in this package:

| File | What it is |
|---|---|
| `design/story_bible_v2.md` | The full story: prologue, Part I chapters, all mission beats, characters, mysteries, viral systems. **Source of truth for story.** |
| `design/technical_plan.md` | Engine choice, scope, map, monetisation, performance budget, risks. |
| `source_docs/Open_World_Bible_v1.0.docx` | Hiri's original world bible (written for a GTA mod; ideas only, nothing copied). |
| `source_docs/Sheru_Bhai_Mumbai_Origins_Part_I.docx` | Hiri's original story draft (superseded by story bible v2). |
| `sheru-game/` | The Godot 4.8 project, with full git history (`git log`). |
| `screens/` | Rendered screenshots from the build (v1, v2, v3 = current white Sheru). |
| `apk/` | Latest sideloadable Android APK (test-signed). |

---

## 1. The goal (Hiri's words, condensed)

- An **original GTA-style open-world Android game**, set in Mumbai with an Indian theme, starring the **Sheru Bhai
  characters from viral Instagram/YouTube reels** (a lion gangster in a white suit and his animal crew).
- Public release, **target 1M+ downloads**. Story, hook and gameplay should be "number one".
- Story should read like **"a crazy million-seller novel"**, very exciting, and go viral with people who watch the reels.
- **Professional cutscenes** at the start of the game and in missions, "just like GTA games".
- **Dialogue in Hindi slang, subtitles in Roman Hindi (Hinglish)**, e.g. "Bhai, aaj kya khareedna hai?".
- Graphics must look good **and run on any Android phone** (target 30 FPS on 4 GB RAM phones, install < 300 MB).
- Game mechanics should feel **near to real** (driving, braking, fighting).
- **Modular code** so the open world, storyline and missions can grow in updates.
- Revenue from **ads**; budget is low, focus on building the game.

## 2. Standing rules (do not break these)

1. **Never use, read or reference GTA / Rockstar code or assets, or the reVC decompilation.** Hiri once sent a reVC zip;
   it was declined and is deliberately NOT in this package. Design systems from general game-dev knowledge and the bibles.
   Keep the game original, not a GTA copy (no GTA names, map layouts, HUD clones, logos or music).
2. **Code stays local. No GitHub pushes, no repo creation by the AI.** Hiri copies the folder to their local "Sheru"
   folder and handles GitHub personally.
3. **Sheru's look follows Hiri's reference picture** (a white lion, see §4). Hiri overrides any other research.
4. **Hindi slang dialogue with Roman-script subtitles** everywhere. Use `{cast_id}` tokens in text, never hard-coded names.
5. **Character rights risk:** the reel characters have no confirmed owner/licence. Everything about names and looks is
   data in `data/cast.json`. A complete backup cast (`original` set; Sheru becomes "Veer", golden lion) is one switch away:
   `data/config.json → "active_cast_set": "original"`. Before public release: trademark search + licence from the reel
   creators, or ship the backup cast.
6. **Part I is melee-only.** `autoload/weapon_policy.gd` blocks firearms, ammo, explosives, projectiles and mounted
   weapons (also on save load).
7. **Ads rules:** no interstitials in the first 10 minutes or during missions; rewarded ads optional and capped (12/day);
   never sell in-game cash. Cosmetics + "remove ads" are the paid items.
8. **Progress reporting:** Hiri tracks work against this 14-step list. Keep this exact order and wording:
   1. setup Godot · 2. story bible v2 · 3. registry · 4. procedural city · 5. player/melee · 6. vehicles ·
   7. traffic/peds/police AI · 8. cameras/cutscenes · 9. mission runner + P0 + M01–M08 · 10. economy/jobs/save/weapon lock ·
   11. HUD/minimap/touch/menus · 12. ads hook + Android export · 13. headless tests + playthrough · 14. copy to project files + handoff.
   All 14 are done for Part I chapter 1.

## 3. Story decisions (details in `design/story_bible_v2.md`)

- **Opening hook:** a playable flash-forward prologue **P0 "Billion Trillion Ghop Ghop"**. Sheru in the white suit at a
  luxury auction ("boli") wins Lot 47, an old rusty taxi, with a bid of "billion trillion ghop ghop dollar". Then his cub
  (Chota Sheru) is kidnapped by Bagha for a masked villain, **Sultan**. Cut to "**Kuch saal pehle… ₹47**": Sheru broke on the street.
- **Part I "Sadak Se Izzat Tak"** (rise from the street). Chapter 1 = M01–M08 (built). Chapter 2 = M09–M16 (designed, not built).
- Mission order (note M02/M03 were swapped vs the old doc): P0 Billion Trillion Ghop Ghop · M01 Aakhri Date ·
  M02 Meter Down (taxi) · M03 No Vacancy · M04 Sandu ka Dhaba · M05 Kutta Gang · M06 Chintu Online (unlocks the chashma move) ·
  M07 Monsoon Shift · M08 Chhat Mil Gayi. M16 = Dog Don boss fight, the "tadban" chant is born, cliffhanger "47 wala zinda hai".
- **Mysteries/payoffs:** ₹47 = the missing father's last change; the father drove taxi number 47 (payoff M28 via Gajju).
  Sultan's identity is a Part II reveal. Panther was the guard the night the father vanished (M35). Raja is the leak (M34).
- **Viral systems:** "Tadban" mission-passed sting, boli (auction) mini-game, chashma slow-mo move (sunglasses on, 25 s
  cooldown), followers meter, one-liner share cards (9:16), selfie/photo mode.

## 4. Character look decisions

- **Sheru (Dec 14, from Hiri's own picture):** WHITE lion, cream-white fur, long flowing white mane down to the chest,
  amber eyes, muscular build; signature outfit = white 2-button suit over a white shirt (no waistcoat), **layered gold
  chains (3 strands)**, small gold lapel pin, gold watch on left wrist, white shoes, **round dark sunglasses with gold
  frames**, half-open confident snarl. In the early "poor" missions he wears plain clothes; the suit appears in P0 and after his rise.
- Panther (bodyguard) = black panther in a black suit, green eyes. Boli Baba (auction host) = deer in a black tux.
  Kala Don = black-maned lion with red eyes. Sultan = masked, long coat, ring. Raja = dark-maned lion.
- Hiri disliked "blocky" characters. Current characters are smooth cartoon (toon-shaded, outlined) models built in code.
- **Open decision:** how to get final character art for launch. Recommended: AI-generated 3D models + auto-rig
  (cheap), alternatives: hire a 3D artist, or keep the in-code characters. Only `actors/character_model.gd` needs replacing.

## 5. Technical decisions

- **Engine:** Godot 4.8 stable, GDScript, Mobile renderer, Jolt physics. (Chosen for free licence, small APK, good Android export.)
- **Data-driven:** all content is JSON in `data/` (cast, zones, vehicles, items, jobs, shops, safehouses, factions, anchors,
  missions). Content packs in `data/packs/` merge on top. Missions are JSON step lists run by `missions/mission_runner.gd`.
- **Map:** procedural stand-in of Mumbai (Fort → Sion) from `data/world/layout.json`. Plan: launch with 4 areas at 1:1
  scale (zones Z02, Z04, Z05, Z06), add a zone per update; `tools/osm_pipeline.md` explains moving to OpenStreetMap data.
  Use a floating origin when the map grows.
- **Scope:** launch = Prologue + chapters 1–2 (M01–M16); then one chapter + one zone per update.
- **Characters** are merged ("baked") into one vertex-coloured mesh per body part and cached by `cast_id|outfit|part`,
  so 12 characters build in ~0.4 s first time and ~2 ms each after.
- **Vehicles:** grip-budget tyre model, realistic engine curve, braking without overshoot, drag, bicycle-model steering,
  skids, body roll/pitch. Measured: sedan 0–100 km/h 12.2 s, 60–0 braking 17.6 m, top 115 km/h.
- **Melee:** inertia, 3-hit combos (finisher ×1.6), stamina, hit-stop, stagger, front-only blocking.
- **Ads:** `autoload/ad_service.gd` with providers admob / debug / none. `data/config.json` has Google's public TEST AdMob ids;
  replace before release. AdMob needs the Gradle (AAB) build + plugin (`docs/ADS.md`).
- **Android:** package `com.sherubhai.mumbaiorigins` (change before first Play upload, it can never change after),
  min SDK 24, target 35, arm64 + armv7, landscape immersive.

## 6. Codebase map (`sheru-game/`)

| Folder | Contents |
|---|---|
| `autoload/` | Singletons: `registry` (loads data, cast set, anchors, `{id}` text tokens), `game_state`, `economy`, `clock`, `wanted`, `missions`, `jobs`, `save_system`, `settings` (quality tier), `ad_service`, `analytics`, `weapon_policy`, `events` (signal bus) |
| `actors/` | `player.gd`, `npc.gd`, `vehicle.gd` (physics), `vehicle_model.gd`, `traffic_driver.gd`, `police_driver.gd`, `character_model.gd` (all animal characters) |
| `world/` | `world.gd` (game scene, chashma move, lighting), `city_builder.gd`, `road_graph.gd`, `population.gd` (traffic/peds), `camera_rig.gd`, `cutscene_player.gd`, `interiors.gd`, `interactable.gd`, `objective_marker.gd`, `mesh_kit.gd` |
| `missions/` | `mission_runner.gd`: one function per step type |
| `ui/` | `hud.gd` (subtitles, choices, banners, letterbox), `minimap.gd`, `touch_controls.gd`, `ui_kit.gd` (`UIKit.place()` for layout) |
| `scenes/` | `main.tscn/gd`: main menu, pause menu, settings |
| `shaders/` | building (windows), road, water |
| `data/` | All content (see §5) |
| `tests/` | Headless and render tests (see §7) |
| `tools/` | `check_all.sh` (parse-check), `sync_to_project.sh`, `osm_pipeline.md` |
| `docs/` | `CONTENT_GUIDE.md` (how to add missions, cutscenes, zones, vehicles, packs, swap cast), `ANDROID_BUILD.md`, `ADS.md`, `HANDOFF.md`, this file |

**Mission step types:** act, boli, brawl, carry, charge, chase, checkpoint, collect, cutscene, enter_vehicle, escort,
followers, goto, mash, objective, passenger, pay, save, say, stop_timer, timer, timing, unlock_chashma, wait, watch.
Mission options: `no_tadban`, `on_quit`. The `boli` step is fully cinematic (rival close-ups, choices). See `docs/CONTENT_GUIDE.md`.

**Events bus signals:** player_spawned, player_entered/exited_vehicle, player_died, player_respawned, crime_committed,
wanted_changed, cash_changed, flag_set, unlock_granted, standing_changed, mission_available/started/objective/completed/failed,
job_started/completed/failed, dialogue_line, dialogue_finished, toast, prompt, fade_requested, marker_set/cleared,
ad_finished, interact_pressed.

**Cast fields** (`data/cast.json`): name, title, species, body, mane, eyes, clothes, pants, shoes, height, build, coat,
ring, sunglasses, plus Sheru's suit fields `mane_style:"long"`, `suit_inner`, `suit_chains`, `lapel_pin`, `glasses_frame`, `mouth_open`.

## 7. How to run, test and export

```bash
# Godot 4.8 standard build
godot --headless --path . --import                         # first time: builds class cache
tools/check_all.sh                                         # parse-check every script
godot --headless --path . res://tests/test_data.tscn       # 746 data checks, expect errors=0
godot --headless --path . res://tests/autoplay.tscn        # bot plays P0→M08, expect "AUTOPLAY OK"
godot --headless --fixed-fps 60 --path . res://tests/vehicle_physics.tscn
godot --headless --fixed-fps 60 --path . res://tests/traffic_sim.tscn
# Real rendering (catches visual bugs headless misses):
SHOTS_DIR=/tmp/shots xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 res://tests/screenshots.tscn
xvfb-run -a ... res://tests/lineup.tscn                    # cast lineup + Sheru close-ups to /tmp/lineup
```

**APK (sideload, no Android Studio):** preset "Android APK". Needs Godot 4.8 export templates, `apksigner` + `zipalign`
(placed under `<sdk>/build-tools/36.1.0/`), an empty `<sdk>/platforms/android-36`, and a keystore given by env vars
`GODOT_ANDROID_KEYSTORE_RELEASE_PATH/_USER/_PASSWORD`, then
`godot --headless --path . --export-release "Android APK" builds/sheru-bhai.apk`.
**AAB (Play Store):** preset "Android" (Gradle). Needs Android SDK + JDK 17 + "Install Android Build Template". See `docs/ANDROID_BUILD.md`.
The included APK is signed with a throwaway TEST key. For the Play Store, create your own upload keystore and back it up.

**GDScript gotchas learned here:** warnings for untyped Variant inference are errors in this project (type loop
variables and `:=` from Dictionary values explicitly); lambdas capture locals by value (use an array to return values);
Control positions after `set_anchors_preset` are parent-space, so use `UIKit.place()`; mesh front faces are clockwise
seen from above; RigidBody damping must use `DAMP_MODE_REPLACE`.

## 8. Status (Dec 14, 2026)

Done and verified by tests: main menu → Prologue → M01–M08 playable end to end; 746 data checks pass; bot playthrough
passes with 0 script errors; vehicle and traffic sims; real-render screenshots reviewed; Sheru matches Hiri's picture;
APK exports (~52 MB).

**Not verified (needs a person on a phone):** driving/fighting feel, mission timers (330 s / 420 s) and difficulty,
touch layout on notched screens, FPS on 4 GB phones, AdMob (plugin not installed). No audio exists yet.

## 8a. Status update (Dec 15, 2026, v0.4.0)

- v0.3.0 = PR #3 (playtest fixes). v0.4.0 = voices, sound physics, police-in-car fix, director fixes, props/puddles,
  real driving physics, radio/music. See `docs/MASTER_LIST.md` for every ask and its version.
- Voices: Kokoro-82M (Apache-2.0) per-character locked profiles, `art_src/voice_gen.py`, `data/voice_lines_hi.json`,
  `docs/VOICE_GUIDE.md`. Never change a locked profile; a studio recording can replace any file with the same name.
- Sound: Doppler, inverse-square falloff, air absorption, occlusion, ducking, limiter (`autoload/audio.gd`), checked by
  `tests/sound_check.tscn`. Footsteps by surface via `CharacterModel.footstep_hook`.
- Props: `CharacterModel.hold()` = phone (with caller face), photo / photo_out (front picture or red-ink back), ring.
  Cutscene shots `insert` and `insert_hand` (`reverse` = point of view onto a held screen) in `world/cutscene_player.gd`.
- Version plan agreed with Hiri: v0.5 looks, v0.6 living city, v0.7 story, v0.8 phones/social/pay/map. Wait for
  Hiri's OK before each version from v0.6 on (v0.5 approved).
- QA: `bash tools/qa_all.sh` (data, occupants, van chase, radio, police_car, street_props, sound_check, autoplay);
  cutscene renders with `CINE_QA_DIR=/tmp/cineqa QA_ONLY=P0,M08` on `tests/autoplay.tscn` under xvfb.

## 8b. Status update (Dec 15, 2026, v0.5.0 LOOKS)
- Sky: `shaders/sky.gdshader` (haze, sun/moon, clouds, stars), AgX exposure, fog; refreshed 4x/s on phones (world.gd `_sky_t`).
- Sea: Gerstner `shaders/water.gdshader` + `world/ocean.gd` (same waves on CPU for buoyancy), `world/sea_fx.gd` (tetrapods, spray, floating/sinking). Test: `tests/sea_check.tscn` (qa_all step 5f).
- City: building styles per zone (`data/zones.json` "styles": deco/chawl/basti/glass via `shaders/building.gdshader`), paving shader, heritage station, Queen's Necklace lamps, rooftop hoardings (`shaders/hoarding.gdshader`, fictional ads).
- Vehicles: `art_src/vehicles.py` (Blender) builds 56 fictional designs to `art/vehicles/*.glb` + `data/vehicle_models.json` (size, tint, seat, roof_in, floor). `Vehicle.setup(cls, col, variant)` picks a design; `VehicleModel._build_glb` tints "Paint", vertex-coloured "Detail" material, wheel pivots, night lamps (`set_lights`), mesh dents (`dent_mesh`). Primitive bodies remain the fallback.
- Occupant test (`tests/occupants.tscn`) now covers every design x 5 drivers and checks roof, floor, nose and doors using skeleton bones.
- Look-dev: `tests/city_tour.tscn` (CITY_ONLY=views; prints PERF draw calls), `tests/fleet.tscn` (every vehicle design).
- Sheru paws/cuffs and cast paws/eyes/whiskers upgraded in `art_src/sheru_model.py` / `art_src/cast_models.py`.

## 8c. Status update (Dec 15, 2026, v0.5.1 cast remodel + v0.6.0 LIVING CITY)
- v0.5.1: `art_src/cast_models.py` sculpts heads per species (metaball recipe -> voxel remesh -> brushes -> decimate 7k/2.4k tris -> region materials), strand-card fur via `card_material()` (ManeCard_<id>).
- Street life: `data/street_life.json` (personas, hourly schedule, activities, rain, barks in Roman + Devanagari). `actors/npc.gd` activity state (phone calls, chats, window shopping, umbrellas, near-miss shouts, crash watchers, witness police calls, fan selfies). Barks: `Audio.bark()`; voices from `art_src/street_barks_gen.py` (ped_m, ped_m2, ped_f, ped_f2 + shopkeeper profiles, all locked). `Events.street_incident`. Test: `tests/street_life.tscn` (qa 5g).
- Gangs: `data/turf.json` (8 turfs, owners, capture_after mission, war/counter-attack/skirmish settings), gang member models `gang_<faction>_0/1` in `data/cast.json`, `GameState.turf_owner` (saved), `Registry.turf_at()`, minimap tint, `world/gang_turf.gd` (crews, wars in 3 waves, turf flips to safed_panja, counter-attacks, border skirmishes; off during missions). NPC role "gang". Test: `tests/gang_turf.tscn` (qa 5h).
- Shops + mall: `data/shops.json` "stores" (4 shops + `sitara_mall`), `data/items.json`, `world/stores.gd` (shopfront on the street, interior far below the map at y=400, keeper with story lines once per flag, buy heals/adds followers; mall = two-level atrium, 22 store fronts, escalator, fountain, shoppers, guard, `mall` music). Props from `art_src/props.py`. Test: `tests/stores.tscn` (qa 5i; SHOTS_DIR=dir renders front/inside).
- Aura stings: mall entrance, gang war win, counter-attack repelled, buying a style item; fight score during wars.

## 8d. Status update (Dec 16, 2026, v0.7.0 story merge + v0.8.0 phone/map + v0.9.0 Ch3 & launch prep)
- **Branch:** `agent/antigravity-v09` (version bumped to `0.9.0`, `version/code=10` in `project.godot` and `export_presets.cfg`).
- **Director's Pass (`T3` + `T4`):** P0 and M01–M16 upgraded with acting moods, gestures, camera cuts, and continuity cleanups.
- **Smartphone & Apps (`v0.8.0`):** `ui/phone/` framework (`phone.gd`, `home_screen.gd`, `apps/{contacts,chats,camera,maps,music,notes,settings,gram,news,pay,rides}_app.gd`), `data/{phone_apps,chats,social,news}.json`. Triggered via `Tab` (`phone` action) or HUD phone button (keeps `P` bound to Pause).
  - **GullyGram (`gram_app.gd`):** Mission feed (`P0–M24`), live trends, post likes, and Reels with 30 s cooldown, 3/day cap, 10-reel history, and a separate `@sheru_official` follower counter stored in `GameState.evidence_flags["gram_followers"]` (leaving HUD `Chintu ka channel` story milestones untouched).
  - **PaisaPay (`autoload/pay.gd`, `autoload/economy.gd`, `world/stores.gd`):** Cash Wallet + Bank balance, ledger history, transfer/deposit, and "Cash ya Scan?" shop QR checkout. Fictional brands only. Test: `tests/pay_check.tscn`.
- **OpenStreetMap Pipeline (`v0.8.0`):** `art_src/osm_import.py`, `data/world/osm_roads.json`, `data/world/OSM_LICENSE.txt` (ODbL), `world/road_graph.gd` (binary min-heap A*, validated `_build_osm`), and ODbL credits in `scenes/main.gd` & `README.md`. Kept dormant (`"osm": false` in `data/world/layout.json`) until all zone blocks and anchors are snapped.
- **Launch Prep (`v0.9.0`):**
  - **Privacy / Ads / Analytics:** `autoload/analytics.gd` (off until `privacy_consented && analytics`), `autoload/ad_service.gd` (`>= 360 s` interstitial cap, mission/cutscene guards, `request_rewarded_checkpoint_retry`), `ui/privacy_screen.gd`, Settings Privacy tab, `docs/store_listing.md`. Test: `tests/ads_check.tscn`.
  - **Onboarding & UI i18n:** `ui/tutorial.gd` + `data/tutorial.json` (7 non-blocking cards), `UIKit.t()` + `data/i18n/{hi_roman,en}.json` (81 keys), runtime `ui_language` toggle in `Settings`.
- **Chapter 3 Content (`v0.9.0`):**
  - **Missions M17–M24 (*Sheher Ke Khiladi*):** `data/missions/m17_*` through `m24_*` covering Fox Seth, Bhainsa Don, M21 auction loss with Meera at Fox's side, M23 Kala Don confrontation (`"Safed suit pehenne se sher nahi banta"` / `"Tu us raat wahan tha na?"`), plus matching `social.json` & `news.json` entries.
  - **Places & Interiors (`world/interiors.gd`, `world/city_builder.gd`, `world/mesh_kit.gd`, `data/world/{layout,anchors}.json`):** BKC Glass Towers (`glass_towers` landmark), Fox Seth's Office interior (`build_fox_office`), Sone Ki Boli hall upgrade (`AUCTION_MEERA`, `AUCTION_FOYER`, batched sconces), and Bhainsa's Dairy Yard (`dairy_yard` prop) using `MultiMeshInstance3D` batching (`MeshKit.multi_box` / `multi_cyl`).
  - **Boli v2 (`missions/boli_v2.gd`, `data/boli_presets.json`, `ui/hud.gd`, `missions/mission_runner.gd`):** Rival AI bidder personalities (`fox_seth`, `kala_don`, `bhainsa`), `[BLUFF]` evaluation & hype panel, and Indian number word ladder up to `"Billion Trillion Ghop Ghop Dollar"` for M21 & M43. Test: `tests/boli_check.tscn`.
- **Pending Verification (Godot 4.8 not installed locally on Mac):** Run `bash tools/qa_all.sh` (includes `test_data.tscn`, `pay_check.tscn`, `ads_check.tscn`, `boli_check.tscn`, `autoplay.tscn`), generate Ch3 Kokoro voices (`art_src/voice_gen.py`), wire AdMob SDK (`docs/ADS.md`), and export signed AAB/APK.

## 8e. Status update (Dec 16, 2026, v0.10.0 Chapter 4 + Play Store prep)
- **Branch:** `claude/v0.10-chapter4` (from `main` `523c56c`; version bumped to `0.10.0`, `version/code=11` in `project.godot` and `export_presets.cfg`).
- **Chapter 4 Content (`M25–M32`, *Mumbai Ka Hisaab*):**
  - **Missions (`data/missions/m25_*` .. `m32_*`):** Full 8-episode Chapter 4 arc with Kala Don & Bagha, M28 midpoint reveals (Gajju's Taxi 47 confession, Ammi's `"Angoothi pe S tha"`, and Abba's 12th cassette), M29 & M31 crew-leak tension (zero Part II spoilers), M32 Mahim Garage arson showdown + Bagha boss fight, and the Chapter 4 Flash-Forward (`AUCTION_STAGE_VIEW`, Taxi 47 empty glovebox).
  - **Places & Collectibles:** Added Worli `BLACK_CLAW_YARD` (`black_claw_yard` batched `MultiMesh` compound in `world/city_builder.gd`), `BLACK_CLAW_GATE`, `WORLI_PIER_ALLEY`, and `KALA_CONVOY_START` in `data/world/anchors.json`; added Tape 12 (`"placed": false`) to `data/tapes.json`; added Chapter 4 clues (`clue_claw_ledger`, `clue_gajju_truth`, `clue_ammi_ring`, `tape_12`, `clue_crew_leak`, `clue_unknown_caller`, `clue_workshop_ashes`, `clue_glovebox_empty`) to `data/theory_board.json`.
  - **Phone Feed, News, Chats & Devanagari Voice Text:** Extended `data/social.json`, `data/news.json`, and `data/chats.json` through `M32`; exported `docs/voice/recording_script.csv` (443 total rows) and added all 68 Chapter 4 / Tape 12 Devanagari Hindi entries to `data/voice_lines_hi.json` (zero `!!`, zero unmapped lines).
  - **Tests & Play Store Docs:** Extended `tests/autoplay.gd` & `tools/qa_all.sh` to `STOP_AFTER=M32`; updated `docs/store_listing.md` to 33 episodes (P0 + Ch 1–4); added `docs/PLAY_STORE_CHECKLIST.md`.
- **Pending Verification (Godot 4.8 not installed locally on Mac):** Run `tests/test_data.tscn`, `tests/autoplay.tscn` (`STOP_AFTER=M32`), Kokoro TTS generation for Ch4 lines (`art_src/voice_gen.py`), and universal AAB/APK export.

## 9. Future plan (in order)

1. **Phone playtest** of the APK, P0 → M08; tune timers, enemy health, car handling, traffic density, touch layout.
2. **Audio:** music, the "Tadban" mission-passed chant sting, SFX (engines, punches, city ambience, rain), voice barks
   in Hindi slang. Biggest missing "professional" piece.
3. **Chapter 2 (M09–M16)** as mission JSON from story bible v2, ending with the Dog Don boss fight and "47 wala zinda hai".
4. **Viral features:** one-liner share cards (9:16 image export), selfie/photo mode, followers meter growth.
5. **Final character art:** decide AI 3D models + auto-rig vs artist; replace `CharacterModel` (and later `VehicleModel`); keep data-driven colours/fields.
6. **Rights:** trademark search; licence from reel creators, or switch to the `original` cast before release.
7. **Map:** real-scale 4 launch areas (Z02, Z04, Z05, Z06) via the OSM pipeline; floating origin.
8. **Release prep:** own package name, upload keystore, real AdMob ids + plugin, AAB, Play listing, privacy policy,
   analytics events, performance pass (30 FPS on 4 GB phones, < 300 MB).
9. **Post-launch:** one chapter + one zone per update (Part I chapters 3+, M17–M35 mysteries), cosmetics shop, events.
