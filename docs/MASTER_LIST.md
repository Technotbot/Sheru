# Sheru Bhai: master list of every ask

Every request from Hiri since day one, in one place, with its status.
Each update ends by re-checking this list. Status: DONE, IN PROGRESS, TO DO.
Last updated: Dec 16 2026, 00:15 IST (v0.9.0 release prep on agent/antigravity-v09).

## Version plan (agreed with Hiri, Dec 15 2:41-3:03 AM)
- v0.4: what's built (voices, sound physics, police-in-car, director fixes, props and puddles, driving physics, radio/music) + PR.
- v0.5 LOOKS: Sheru and cast realism, 50+ vehicles, Mumbai look, Marine Drive water, city look, performance.
- v0.6 living city: street life, gangs, shops and shopkeepers, mall (with its music).
- v0.7 story: story v3, acting, director's pass on every scene, Chapter 2 (M09-M16).
- v0.8 online life: smartphone + 11 apps, GullyGram & Reels, Mumbai Khabar, PaisaPay QR, Sawari jobs, OSM 1:1 road pipeline (dormant behind osm=false).
- v0.9 Chapter 3 & launch prep: Chapter 3 (M17-M24), BKC glass towers, Fox Seth's office, Sone Ki Boli hall upgrade, Bhainsa's dairy yard, Boli v2 (bluffs & AI personalities), consent/ads/analytics, tutorial, Roman Hindi/English UI i18n, Play Store listing.

## Ground rules (always on)
- DONE (ongoing): Original game, GTA-style but not a GTA copy. No GTA/Rockstar/reVC code or assets, ever.
- DONE (ongoing): Android app, public release, target 1M+ downloads, runs on low-end phones (30 FPS on 4 GB phones, under 300 MB).
- DONE (ongoing): Modular and data-driven, so we can keep expanding. Ads for revenue, low budget.
- DONE (ongoing): Cast is data, so the backup "Veer" cast can be swapped in if reel rights fail.
- DONE (ongoing): Voices are never cloned from a real person without their written consent.
- DONE (ongoing): Code lives on GitHub (Technotbot/Sheru) via PRs. The latest APK goes in releases/ after each update.
- DONE (ongoing): Think big: a viral game maker using the trend as fuel, plus GTA-6-level realistic systems that still run on low-end phones.
- IN PROGRESS (every update): End each update with an in-depth QA pass for bugs, continuity flaws, clipping, floating people and vanishing props.

## Story
- DONE: Novel-level, viral storyline ("crazy million-seller novel"). Story bible v2.
- DONE: Playable flash-forward prologue (boli auction, "billion trillion ghop ghop dollar").
- DONE: Hindi slang dialogue with Roman Hindi subtitles.
- DONE (v0.7): Story v3 features built (cold opens, stingers, "Agle episode mein", Abba's 12 tapes, theory board).
- DONE (v0.7 + T4): Missions M09 to M16 (Chapter 2) with director's pass: cliffhangers, Dog Don boss fight, "47 wala zinda hai".
- DONE (v0.9.0): Chapter 3 (M17-M24 "Sheher Ke Khiladi"): Fox Seth & Bhainsa Don, M21 first boli loss with Meera at Fox's side, M23 Kala Don confrontation ("Safed suit pehenne se sher nahi banta" / "Tu us raat wahan tha na?"), BKC Glass Towers, Fox Seth's Office, Bhainsa's Dairy Yard, Sone Ki Boli hall upgrade, Boli v2 (bluffs, rival AI personalities, Indian number words through Billion Trillion Ghop Ghop Dollar).
- TO DO (v0.9.x audio): Generate/verify Kokoro voices (`art_src/voice_gen.py`) for new Chapter 3 spoken lines.

## Characters and acting
- DONE: Fix backward legs and glitched people.
- DONE: Proper 3D models for the cast (Blender, 43 models).
- DONE (v0.5.0): Sheru realism pass (paws with jointed fingers and claws, cuffs, fitted watch, soles; head/mane/whiskers/textures from v0.2), to match Hiri's reference picture (white lion, long white mane, white suit, gold chains, gold-rim round shades). Sculpted lion head, 1,400-strand mane, whiskers, fur and fabric textures, muscular tailored suit, real paws and shoes.
- DONE: Emotions, gestures and listeners looking at the speaker in cutscenes.
- DONE: Professional acting in cutscenes. Ongoing polish.
- DONE (v0.4): Natural physics on bodies: weighty knockdowns and falls (hit-stop, body-fall thud, dust, camera shake).
- DONE (v0.5.1: sculpted species heads with brow, cheekbones, muzzle, eye sockets, lip line, nostrils, wrinkles; painted fur regions and real tiger stripes; strand-card lion manes and fur ruffs on the named cast; v0.5.0: paws/claws, eyelids, catchlights, wet noses, whiskers): Cast realism pass: research every reel character online and remodel them ultra-realistic (Panther, Sandu, Kala Don, Dog Don, Fox Seth, Bhainsa, Tigu, Meera, deer auction host and the rest).
- DONE (v0.7 + T3/T4): Director's pass & acting/gestures/camera beats across P0 and M01-M16; continuity_check passes with 0 errors across P0-M24.
- TO DO (v0.7/v0.9 Godot QA): Render and review cutscene frames (`CINE_QA_DIR`) under Godot 4.8 once installed on the build machine.

## Cutscenes and execution quality
- DONE: Professional, dramatic cutscenes (handheld camera, depth of field, shake, colour grade).
- DONE: Boli hall: real chairs, lights, chandeliers, curtains, stage, red carpet. Varied audience, nobody clipping through seats.
- DONE: No rain inside the auction hall.
- TO DO (v0.7): Cutscene QA: render and review every shot of every mission for missing props, and for floating or clipping people.
- DONE (v0.3): No heads popping out of car roofs (new driving pose, drivers fitted under each roof).
- IN PROGRESS (v0.4): Same check everywhere on the map: nobody sitting in the air, no chairs or carpets vanishing.
- DONE (v0.4): Director's pass fixes found in v0.3 QA: phone prop and screen for the video call (caller's face on screen), real mask for the Naqaabposh, ring close-up (gold 'S' signet on the fist), Meera and Sheru on the Marine Drive sea wall, M08 room scene in a real interior (photo with taxi 47 on the front, red ink on the back), crowds gather to watch fights and some film on phones.

## Voice and sound
- DONE (v0.4): Sheru's own locked voice: a deep, calm Hindi voice made with an open-licence voice model. Research found no one owns the reel voice. Locked for all future releases.
- DONE: Voice brief for every character (data/voices.json, docs/VOICE_GUIDE.md, recording script).
- DONE (v0.4): Custom voice on every dialogue line (cutscenes, missions, shopkeepers, street NPC barks) for the whole cast, replacing the babble placeholder.
- DONE (v0.4): Voice document update: lock each character's exact generated voice settings (model voice, blend, speed, pitch) in docs/VOICE_GUIDE.md and data/voices.json.
- DONE (v0.4; mall music comes with the mall in v0.6): Original music: Sheru aura theme, entrance and slow-mo stings, 5 car radio stations with DJs and fake ads, shop/chai/mall/auction/chase/fight music.
- DONE (v0.4): Real sound physics (Doppler, inverse-square falloff, air absorption, occlusion, ducking, limiter), checked by tests/sound_check.tscn (QA step 5e).
- DONE (v0.4): More sounds: footsteps by surface, doors, shop and mall ambience, sirens, crowd reactions, phone camera clicks.
- DONE: SFX: rain, thunder, fights, horns, crashes, engines, crowd, gavel, cash, UI.

## Missions and gameplay
- DONE: Prologue plus M01 to M08 playable, with the bot test playing through them clean.
- DONE (v0.3): Fix the black van not moving in the "Kaali van ka peecha karo" chase.
- DONE: Viral systems: mission-pass sting, boli mini-game, chashma slow-mo, followers meter, share cards, selfie mode.
- DONE (v0.6): Gang turf like GTA: 7 gangs own areas (Kala Don's Black Claw, Dog Don's Kutta Gang, Bhainsa's Iron Horns, Fox Seth's Gold Circle, Tigu's Tiger Racing, the Sultan alliance, Sheru's Safed Panja). Members wear their colours and react to your standing. Gang wars flip areas, rivals counter-attack, and gangs fight each other. Story unlocks turf.
- DONE (v0.6): Street life: NPCs with daily routines, umbrellas in rain, crowds watching fights, phones out filming, police calls, honking and shouting.

## Vehicles and physics
- DONE (v0.4): Real physics: wet-road grip and aquaplaning in puddles, weight transfer, crash dents and smoke, engine power drops with damage, weighty knockdowns, tumbling props.
- DONE (v0.4): Physics extras: tumbling crates, bins and stall props, puddle splashes.
- DONE (v0.5.0): Marine Drive water physics: waves, spray on the sea wall, splashes, things float or sink.
- DONE (v0.5.0, 56 designs, art_src/vehicles.py): 50+ detailed 3D vehicle models (Mumbai cars, taxis, autos, bikes, buses, trucks) with realistic driving physics.

## World
- DONE (v0.5.0): Mumbai look: real street layout, Mumbai-style buildings, Marine Drive with real-feeling sea.
- DONE (v0.6): Enterable shops with finished 3D interiors.
- DONE (v0.6): A mall you can walk into, with its own music.
- DONE (v0.6): Shopkeepers with roles who talk when you buy, with lines that follow the story.
- DONE (v0.3): Police chowki as a proper 3D building (colonial basalt-and-plaster style, arched verandah, tiled roof, signboard, blue lamp, compound, sentry box, barricades).
- DONE (v0.3): Police in a proper khaki uniform (cap, epaulettes, pockets, belt, lanyard, lathi) with 8 different animal faces, including women officers.
- DONE (v0.5.0): City look as close to GTA 6 as possible on phones: sky, lighting, fog, materials, street detail.

## Menus, saving and UI
- DONE (v0.4, Hiri Dec 15 2:32 AM): Police on foot just stood watching when Sheru sat in a car with a wanted level. Now they run to the driver's door and drag him out when the car is stopped or crawling, dive out of the way of a car coming at them, keep pace alongside a moving car, and police cars stop and deploy officers next to a stopped car. Test: tests/police_car.tscn (QA step 5c).
- DONE (v0.3): Mission-fail popup buttons didn't respond on the phone after a police arrest (the touch controls were swallowing the tap).
- DONE (v0.3): Save game: a real "Game Save karo" button in the pause menu, and saves on quit and when the app goes to the background. A save during a mission keeps all progress and restarts that mission.
- DONE (v0.4 branch): Full settings menu like big console games: graphics (quality preset, resolution scale, shadows, draw distance, FPS cap, effects), display (brightness, HUD size and opacity, minimap), controls (sensitivity, invert, button layout and size, vibration, auto sprint), audio (master, music, SFX, voice, ambience, subtitles size and background), gameplay (camera shake, aim assist, difficulty), accessibility, language.

## v0.8: online life and real Mumbai (merged into v0.9.0 release prep)
- DONE (v0.8.0): Phones for everyone (`ui/phone/`): 11-app fictional smartphone OS (Tab / HUD phone button) preserving P for pause.
- DONE (v0.8.0): Phone apps implemented:
  - Camera (`camera_app.gd`): filters, selfie mode, photo mode; clue flagging.
  - GullyGram & Reels (`gram_app.gd`, `data/social.json`): mission feed P0-M24, trending tags, 30s cooldown, daily cap (3/day), 10-reel history, separate `@sheru_official` follower counter (`evidence_flags.gram_followers`, keeping `Chintu ka channel` untouched).
  - Maps (`maps_app.gd`): GPS waypoints and nearby services list.
  - Contacts & Chats (`contacts_app.gd`, `chats_app.gd`): story/gang message threads.
  - Sawari (`rides_app.gd`): side-jobs launcher (taxi, courier).
  - PaisaPay (`pay_app.gd`, `autoload/pay.gd`, `world/stores.gd`): Wallet + Bank accounts, transaction ledger, Cash vs QR scan choice at shops. Fictional branding only.
  - Music player (`music_app.gd`): on-foot radio playback.
  - Mumbai Khabar (`news_app.gd`, `data/news.json`): mission headlines (P0-M24), Wanted stars, and gang-turf news.
  - Notes (`notes_app.gd`): Theory Board / Abba's tapes shortcut.
  - Phone Settings (`settings_app.gd`): wallpaper & ringtone themes.
- DONE (v0.8.0 pipeline, dormant): Real Mumbai OSM importer (`art_src/osm_import.py`, `data/world/osm_roads.json`, `data/world/OSM_LICENSE.txt`, ODbL credits in `scenes/main.gd` & `README.md`, binary-heap A* + clean `_build_osm` fallback in `world/road_graph.gd`, `"osm": false` default until all zones & anchors are converted).
- TO DO (post-v0.9): Snap all Z02-Z06 anchors & cover all zones with OSM road blocks before flipping `layout.json` `osm: true`.

## v0.9.0: monetization, privacy, onboarding & Chapter 3
- DONE (v0.9.0): Consent-gated analytics (`autoload/analytics.gd`), AdService rules (`>= 360s` interstitial cap, mission/cutscene guards, rewarded retry/caps), `PrivacyScreen` (`ui/privacy_screen.gd`) + Privacy Settings tab.
- DONE (v0.9.0): Contextual 7-card Tutorial (`ui/tutorial.gd`, `data/tutorial.json`), Roman Hindi + English UI toggle (`UIKit.t`, `data/i18n/{hi_roman,en}.json`), Play Store listing draft (`docs/store_listing.md`).
- TO DO (v0.9.0 build): Replace placeholder `PRIVACY_POLICY_URL`, wire real AdMob SDK/Gradle plugin (`docs/ADS.md`), install Godot 4.8 and run `tools/qa_all.sh` + export signed AAB/APK.

## v0.10.0: Chapter 4 (Mumbai Ka Hisaab) & Play Store readiness
- DONE (v0.10.0): Chapter 4 missions `M25–M32` (*Mumbai Ka Hisaab*) featuring Kala Don & Bagha, `M28` Gajju/Ammi (`"Angoothi pe S tha"`) & Tape 12 payoff, `M29`/`M31` crew-leak plants (no Part II spoilers), `M32` Mahim workshop fire + Bagha boss fight + Auction Hall empty-glovebox flash-forward.
- DONE (v0.10.0): Worli `BLACK_CLAW_YARD` (`black_claw_yard` batched prop) & Chapter 4 anchors (`data/world/anchors.json`), Tape 12 (`data/tapes.json`), Chapter 4 Theory Board clues (`data/theory_board.json`), `social.json`/`news.json`/`chats.json` through `M32`, and all 68 Chapter 4 Devanagari Hindi entries in `data/voice_lines_hi.json` (443/443 CSV rows mapped).
- DONE (v0.10.0 docs): Updated Play Store listing (`docs/store_listing.md`) for 33 episodes (P0 + Ch 1–4) and added step-by-step `docs/PLAY_STORE_CHECKLIST.md`.
- TO DO (v0.10.0 build): Run Godot 4.8 QA (`autoplay` P0..M32 + cutscene render review), generate Kokoro voices for Ch4 lines (`art_src/voice_gen.py`), finish Hiri's Play Console items (`docs/PLAY_STORE_CHECKLIST.md`), and export universal AAB/APK.

## Release
- DONE: v0.1.0 / v0.1.1 APKs. PR #1 merged.
- DONE: v0.2.0, PR #2 with APK in releases/.
- DONE: v0.3.0, PR #3 with APK in releases/ (Dec 15, 1:20 AM).
- DONE (v0.5.0: vehicle draw calls cut ~50%, sky refresh throttled, low-tier trims): Performance pass: 30 FPS on 4 GB phones, under 300 MB, quality presets checked.
- DONE (v0.4): Sheru app icon (white Sheru, gold glasses and chains, maroon-gold badge, Android adaptive icon).
- DONE (v0.9.0 prep): Version bumped to 0.9.0 (`project.godot`, `export_presets.cfg`), `releases/README.md`, `MASTER_LIST.md`, `AI_HANDOFF.md`, and `CHANGELOG_FOR_CLAUDE.md` updated.
- TO DO (release build): Run `tools/qa_all.sh` under Godot 4.8, generate Ch3 TTS voices, export signed universal APK / Play AAB, and open PR.
