# Sheru Bhai: master list of every ask

Every request from Hiri since day one, in one place, with its status.
Each update ends by re-checking this list. Status: DONE, IN PROGRESS, TO DO.
Last updated: Dec 15 2026, 12:10 AM IST.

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
- TO DO: Build the story v3 features into the game after Hiri's review.
- TO DO: Missions M09 to M16 (chapter 2).

## Characters and acting
- DONE: Fix backward legs and glitched people.
- DONE: Proper 3D models for the cast (Blender, 43 models).
- IN PROGRESS: Sheru realism pass, to match Hiri's reference picture (white lion, long white mane, white suit, gold chains, gold-rim round shades). Sculpted lion head, 1,400-strand mane, whiskers, fur and fabric textures, muscular tailored suit, real paws and shoes.
- DONE: Emotions, gestures and listeners looking at the speaker in cutscenes.
- DONE: Professional acting in cutscenes. Ongoing polish.
- TO DO: Natural physics on bodies: weighty knockdowns and falls.

## Cutscenes and execution quality
- DONE: Professional, dramatic cutscenes (handheld camera, depth of field, shake, colour grade).
- DONE: Boli hall: real chairs, lights, chandeliers, curtains, stage, red carpet. Varied audience, nobody clipping through seats.
- DONE: No rain inside the auction hall.
- IN PROGRESS: Cutscene QA: render and review every shot of every mission for missing props, and for floating or clipping people.
- IN PROGRESS: No heads popping out of car roofs (new driving pose, drivers fitted under each roof).
- TO DO: Same check everywhere on the map: nobody sitting in the air, no chairs or carpets vanishing.

## Voice and sound
- IN PROGRESS: Sheru's own locked voice: a deep, calm Hindi voice made with an open-licence voice model. Research found no one owns the reel voice. Locked for all future releases.
- DONE: Voice brief for every character (data/voices.json, docs/VOICE_GUIDE.md, recording script).
- TO DO: Generated voice lines for the other main characters.
- DONE: SFX: rain, thunder, fights, horns, crashes, engines, crowd, gavel, cash, UI.

## Missions and gameplay
- DONE: Prologue plus M01 to M08 playable, with the bot test playing through them clean.
- IN PROGRESS: Fix the black van not moving in the "Kaali van ka peecha karo" chase.
- DONE: Viral systems: mission-pass sting, boli mini-game, chashma slow-mo, followers meter, share cards, selfie mode.
- TO DO: Gang turf like GTA: 7 gangs own areas (Kala Don's Black Claw, Dog Don's Kutta Gang, Bhainsa's Iron Horns, Fox Seth's Gold Circle, Tigu's Tiger Racing, the Sultan alliance, Sheru's Safed Panja). Members wear their colours and react to your standing. Gang wars flip areas, rivals counter-attack, and gangs fight each other. Story unlocks turf.
- TO DO: Street life: NPCs with daily routines, umbrellas in rain, crowds watching fights, phones out filming, police calls, honking and shouting.

## Vehicles and physics
- TO DO: Real physics: wet-road grip, suspension and weight transfer, crash damage that changes handling, tumbling props.
- TO DO: 50+ detailed 3D vehicle models (Mumbai cars, taxis, autos, bikes, buses, trucks) with realistic driving physics.

## World
- TO DO: Mumbai look: real street layout, Mumbai-style buildings, Marine Drive with real-feeling sea.
- TO DO: Enterable shops with finished 3D interiors.
- TO DO: Shopkeepers with roles who talk when you buy, with lines that follow the story.
- IN PROGRESS: Police chowki as a proper 3D building (colonial basalt-and-plaster style, arched verandah, tiled roof, signboard, blue lamp, compound, sentry box, barricades).
- IN PROGRESS: Police in a proper khaki uniform (cap, epaulettes, pockets, belt, lanyard, lathi) with 8 different animal faces, including women officers.
- TO DO: City look as close to GTA 6 as possible on phones: sky, lighting, fog, materials, street detail.

## Menus, saving and UI
- IN PROGRESS: Mission-fail popup buttons didn't respond on the phone after a police arrest (the touch controls were swallowing the tap).
- IN PROGRESS: Save game: a real "Game Save karo" button in the pause menu, and saves on quit and when the app goes to the background. A save during a mission keeps all progress and restarts that mission.
- TO DO: Full settings menu like big console games: graphics (quality preset, resolution scale, shadows, draw distance, FPS cap, effects), display (brightness, HUD size and opacity, minimap), controls (sensitivity, invert, button layout and size, vibration, auto sprint), audio (master, music, SFX, voice, ambience, subtitles size and background), gameplay (camera shake, aim assist, difficulty), accessibility, language.

## v0.5: online life and real Mumbai (asked Dec 15, 12:23 AM)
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
- TO DO: v0.3: re-render, run every test plus the in-depth QA pass, export the APK, update releases/, open the next PR, sync project files.
