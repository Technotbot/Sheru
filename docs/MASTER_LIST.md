# Sheru Bhai: master list of every ask

Every request from Hiri since day one, in one place, with its status.
Each update ends by re-checking this list. Status: DONE, IN PROGRESS, TO DO.
Last updated: Dec 15 2026, 3:30 AM IST (v0.4 wrap-up; version split agreed with Hiri, nothing removed).

## Version plan (agreed with Hiri, Dec 15 2:41-3:03 AM)
- v0.4: what's built (voices, sound physics, police-in-car, director fixes, props and puddles, driving physics, radio/music) + PR.
- v0.5 LOOKS: Sheru and cast realism, 50+ vehicles, Mumbai look, Marine Drive water, city look, performance. Approved by Hiri at 3:02 AM: start right after the v0.4 PR.
- v0.6 living city: street life, gangs, shops and shopkeepers, mall (with its music).
- v0.7 story: story v3, acting, director's pass on every scene, cutscene QA of all missions, Chapter 2 (M09-M16).
- v0.8: phones and apps, social media, UPI-style pay, precise real Mumbai map (the section below that was called v0.5).
- Wait for Hiri's OK before v0.6, v0.7 and v0.8. QA each update covers what changed.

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
- DONE (doc), awaiting Hiri's review: Story v3, the addictive micro-drama cut (cold opens, stingers, "Agle episode mein", a reveal every 4th episode, Ammi, the black car, Abba's 12 tapes, why Meera left).
- TO DO (v0.7): Build the story v3 features into the game after Hiri's review.
- TO DO (v0.7): Missions M09 to M16 (chapter 2) in the story v3 style: cliffhangers, Dog Don boss fight, "47 wala zinda hai".

## Characters and acting
- DONE: Fix backward legs and glitched people.
- DONE: Proper 3D models for the cast (Blender, 43 models).
- DONE (v0.5.0): Sheru realism pass (paws with jointed fingers and claws, cuffs, fitted watch, soles; head/mane/whiskers/textures from v0.2), to match Hiri's reference picture (white lion, long white mane, white suit, gold chains, gold-rim round shades). Sculpted lion head, 1,400-strand mane, whiskers, fur and fabric textures, muscular tailored suit, real paws and shoes.
- DONE: Emotions, gestures and listeners looking at the speaker in cutscenes.
- DONE: Professional acting in cutscenes. Ongoing polish.
- DONE (v0.4): Natural physics on bodies: weighty knockdowns and falls (hit-stop, body-fall thud, dust, camera shake).
- DONE (v0.5.1: sculpted species heads with brow, cheekbones, muzzle, eye sockets, lip line, nostrils, wrinkles; painted fur regions and real tiger stripes; strand-card lion manes and fur ruffs on the named cast; v0.5.0: paws/claws, eyelids, catchlights, wet noses, whiskers): Cast realism pass: research every reel character online and remodel them ultra-realistic (Panther, Sandu, Kala Don, Dog Don, Fox Seth, Bhainsa, Tigu, Meera, deer auction host and the rest).
- TO DO (v0.7): Professional acting: natural emotions, facial expressions, gestures and body language on every line.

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
- TO DO (v0.6): Gang turf like GTA: 7 gangs own areas (Kala Don's Black Claw, Dog Don's Kutta Gang, Bhainsa's Iron Horns, Fox Seth's Gold Circle, Tigu's Tiger Racing, the Sultan alliance, Sheru's Safed Panja). Members wear their colours and react to your standing. Gang wars flip areas, rivals counter-attack, and gangs fight each other. Story unlocks turf.
- TO DO (v0.6): Street life: NPCs with daily routines, umbrellas in rain, crowds watching fights, phones out filming, police calls, honking and shouting.

## Vehicles and physics
- DONE (v0.4): Real physics: wet-road grip and aquaplaning in puddles, weight transfer, crash dents and smoke, engine power drops with damage, weighty knockdowns, tumbling props.
- DONE (v0.4): Physics extras: tumbling crates, bins and stall props, puddle splashes.
- DONE (v0.5.0): Marine Drive water physics: waves, spray on the sea wall, splashes, things float or sink.
- DONE (v0.5.0, 56 designs, art_src/vehicles.py): 50+ detailed 3D vehicle models (Mumbai cars, taxis, autos, bikes, buses, trucks) with realistic driving physics.

## World
- DONE (v0.5.0): Mumbai look: real street layout, Mumbai-style buildings, Marine Drive with real-feeling sea.
- TO DO (v0.6): Enterable shops with finished 3D interiors.
- TO DO (v0.6): A mall you can walk into, with its own music.
- TO DO (v0.6): Shopkeepers with roles who talk when you buy, with lines that follow the story.
- DONE (v0.3): Police chowki as a proper 3D building (colonial basalt-and-plaster style, arched verandah, tiled roof, signboard, blue lamp, compound, sentry box, barricades).
- DONE (v0.3): Police in a proper khaki uniform (cap, epaulettes, pockets, belt, lanyard, lathi) with 8 different animal faces, including women officers.
- DONE (v0.5.0): City look as close to GTA 6 as possible on phones: sky, lighting, fog, materials, street detail.

## Menus, saving and UI
- DONE (v0.4, Hiri Dec 15 2:32 AM): Police on foot just stood watching when Sheru sat in a car with a wanted level. Now they run to the driver's door and drag him out when the car is stopped or crawling, dive out of the way of a car coming at them, keep pace alongside a moving car, and police cars stop and deploy officers next to a stopped car. Test: tests/police_car.tscn (QA step 5c).
- DONE (v0.3): Mission-fail popup buttons didn't respond on the phone after a police arrest (the touch controls were swallowing the tap).
- DONE (v0.3): Save game: a real "Game Save karo" button in the pause menu, and saves on quit and when the app goes to the background. A save during a mission keeps all progress and restarts that mission.
- DONE (v0.4 branch): Full settings menu like big console games: graphics (quality preset, resolution scale, shadows, draw distance, FPS cap, effects), display (brightness, HUD size and opacity, minimap), controls (sensitivity, invert, button layout and size, vibration, auto sprint), audio (master, music, SFX, voice, ambience, subtitles size and background), gameplay (camera shake, aim assist, difficulty), accessibility, language.

## v0.8: online life and real Mumbai (asked Dec 15, 12:23 AM; was called v0.5 until the Dec 15 split)
- TO DO: Phones for everyone. Sheru gets a full in-game phone: calls, chats, camera/selfie, maps, a bank/pay app, and missions by message.
- TO DO: Phone apps that make the game more fun:
  - Camera with filters, selfie mode and a photo mode; story photos become clue evidence.
  - Reels app: record 15-second clips of stunts and fights, post them, and watch views and followers climb. Viral clips unlock side jobs.
  - Maps with GPS waypoints, traffic and a "nearby" list (chai, garage, hospital, chowki).
  - Contacts and chats: story characters text you, gang threats, Ammi's voice notes.
  - Ride and delivery apps for side jobs (taxi, tiffin, parcel).
  - Bank and pay app: balance, transaction history, and a QR scanner for paying shops.
  - Music player that can play the radio stations on foot.
  - Crime-news app showing your wanted history and gang-war headlines.
  - Notes: Abba's tapes collectibles, a theory board of clues, and a mission diary.
  - Settings and themes for the phone itself (wallpapers, ringtones).
- TO DO: In-game social media: Sheru's follower count, posts from story moments, comments from NPCs and gangs, viral trends that react to what you do.
- TO DO: In-game UPI-style payments: shopkeepers have a QR scanner, and you can pay by scan or in cash. Fictional app names, in-game money only.
- TO DO: Map as a precise copy of real Mumbai: real street layout from OpenStreetMap (ODbL licence, credited), famous places and landmarks recreated, and the shops we build placed at their real-style spots.

## Release
- DONE: v0.1.0 / v0.1.1 APKs. PR #1 merged.
- DONE: v0.2.0, PR #2 with APK in releases/.
- DONE: v0.3.0, PR #3 with APK in releases/ (Dec 15, 1:20 AM).
- DONE (v0.5.0: vehicle draw calls cut ~50%, sky refresh throttled, low-tier trims): Performance pass: 30 FPS on 4 GB phones, under 300 MB, quality presets checked.
- DONE (v0.4): Sheru app icon (white Sheru, gold glasses and chains, maroon-gold badge, Android adaptive icon).
- TO DO (v0.4): Final in-depth QA pass, export APK, update releases/, open PR, sync project files, update handoff docs and this list.
