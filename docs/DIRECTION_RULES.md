# Direction rules: how every scene must be made

Hiri's standards, written down so every scene and every build follows them.
Each rule has an automatic check where one is possible (tests/continuity.gd,
tests/occupants.gd, tests/van_chase.gd, tests/autoplay.gd).

## 1. Think like a movie director, scene by scene
- Every scene answers: who is in frame and why, where each person stands,
  where they move, what the crowd does, what's in the background, the light,
  the music cue, and the camera.
- Characters' status must show. Sheru in the prologue is the boss of the
  universe: an entourage (Panther, Sandu, suited bodyguards in shades) walks
  with him, guests step aside, phones flash, and slow-mo is used on the aura moments.
- Never leave a companion behind. If a character arrives with Sheru, they
  walk with him (`"escort"` on goto steps), or the step says `"alone": true`
  with a story reason.
- Continuity across scenes: anyone who exits a scene must be shown leaving
  or explained. Anyone who appears later must arrive believably. The HUD must match the
  story. Example: the wallet reads ∞ in the billionaire prologue and ₹47 after "Kuch saal pehle".

## 2. Physical correctness (zero tolerance)
- Nobody sits in the air. Every sit pose snaps to a real seat (chair, bench,
  car seat) via `ensure_seat`; extras use `settle()` so poses are fully reached.
- Nobody clips. No heads through car roofs, legs through chairs, ties through jackets.
- Nothing vanishes. Chairs, carpets and props never pop out in a cutscene
  shot (no draw-distance cut-offs inside interiors).
- Weather respects roofs: no rain indoors.
- Every vehicle class must fit its tallest possible driver
  (tests/occupants.gd checks the tallest five drivers in each).

## 3. Missions must work for a real player, not just the test bot
- The test bot may not hide bugs by teleporting. Each chase or escort gets a
  real-play test (see tests/van_chase.gd).
- A fleeing target never parks. It rubber-bands its speed and overtakes traffic.
- Every popup and button must work with touch on a phone, not just a mouse.
- Saving always works: from the pause menu, on quit, and when the app goes
  to the background. A save mid-mission restarts that mission.

## 4. Look and feel
- No boxes standing in for buildings or people. Key places get a proper 3D
  model (the police chowki, auction hall, shops, Marine Drive).
- Police wear proper uniforms and have varied faces (8 animal variants, men and women).
- Crowds are varied. No clones side by side, and nobody intersecting.

## 5. Every update ends with an in-depth QA pass
- Run every test, then render every cutscene shot (CINE_QA_DIR) and review it
  for missing props, floating or clipping people and continuity.
- Re-check docs/MASTER_LIST.md so nothing Hiri asked for is missed.
