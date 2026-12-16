# Voice guide

Generated from `data/voices.json` by `tools/export_voice_script.py`. Every line a character speaks follows their brief, so each voice stays the same all game.

Every spoken line ships as a real voice file in `audio/voice/<cast id>/<line id>.ogg` (mono Ogg Vorbis). The full line list is in `docs/voice/recording_script.csv`; the Hindi (Devanagari) text each line is spoken from is in `data/voice_lines_hi.json`.

## How the voices are made (locked)

All voices come from **Kokoro-82M v1.0** (Apache-2.0 open-licence text-to-speech) run by `art_src/voice_gen.py`. Each character has a locked profile below: a fixed blend of the model's built-in voices, a speed, a pitch shift and an effects chain. Same profile + same text = the same voice in every future release, so never change a locked profile; add new lines with it instead.

- Make or remake lines: `python3 art_src/voice_gen.py --only sheru,meera --check` (`--check` runs speech recognition on every line and lists any that came out unclear).
- A `...` in a line becomes a real pause (Sheru's dramatic beat); each spoken chunk ends with a danda so short words don't get a stray vowel.
- In game, subtitles, cutscene beats and the boli wait for the voice clip to finish, and music and ambience dip under speech.
- A studio recording can replace any line later: same file name, same folder.

**Consent rule:** no voice is cloned or imitated from a real person. The reel voice can only be used if its voice artist agrees in writing.

## Sheru (`sheru`), 135 lines

Late 20s to 30s. Low, calm baritone that never shouts; the quieter he gets, the more dangerous. Slow, deliberate pace with a beat of silence before the punchline. Dry, deadpan wit; a slight smile in the voice on one-liners. Bambaiya Hindi, clean diction.

- Signature: Pause before the last word of a threat; Never raises volume; uses breath and weight instead; One-liners land flat, not jokey
- Never: Shouting; Fast rambling; Cartoon growls
- Sample: "Main Bhai nahi hoon. Abhi sirf Sheru hoon."
- Casting: Cast a deep, calm male voice actor to this brief. Using the reel voice artist's own voice is only possible with their written consent and a recording or licence agreement; no voice cloning without it.
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 80% + am_onyx 20%; speed 0.86; pitch x0.89; effects warm, room

## Sandu (`sandu`), 51 lines

Loud, warm best friend. Big chesty laugh, talks fast when excited, mechanic jokes. Heart on his sleeve; voice cracks when emotional.

- Signature: Laughs at his own jokes; Says 'Bhai' constantly
- Never: Cold or sarcastic
- Sample: "Bhai, dil ka engine theek hai, bas wallet ka battery down hai."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 85% + am_puck 15%; speed 1.10; pitch x0.97; effects bright

## Chintu (`chintu`), 16 lines

Teen hype-man and reel maker. Fast, bright, Gen-Z Hinglish, always half-narrating to his phone camera.

- Signature: 'Content hai content!'; Gasps and hype words
- Never: Slow or flat
- Sample: "Bhai literally aura farming kar raha hai. Content hai content!"
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 100%; speed 1.18; pitch x1.17; effects bright

## Raja (`raja`), 22 lines

Street-smart organiser in his 30s. Even, confident, speaks in proverbs. Later carries guilt: softer, slower, avoids finishing sentences.

- Signature: Proverbs delivered like rules
- Never: Panicky
- Sample: "Akela sher shikaar karta hai. Team sher sheher chalati hai."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 70% + am_michael 30%; speed 1.00; pitch x0.97; effects none

## Panther (`panther`), 25 lines

Bodyguard. Very few words, very low, long pauses. Every line sounds like it cost him something.

- Signature: Two or three words at a time; Silence as an answer
- Never: Chatter; Jokes
- Sample: "Main kam bolta hoon."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 65% + am_onyx 35%; speed 0.82; pitch x0.82; effects warm

## Meera (`meera`), 8 lines

Late 20s, sharp and composed. Warm with Sheru early, guarded later. Speaks clearly, picks words carefully; never a damsel.

- Signature: Calm even when hurt
- Never: Whiny
- Sample: "Sapne dekhna bura nahi, Sheru. Bill bharna padta hai."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hf_alpha 100%; speed 1.00; pitch x1.00; effects room

## Asha Tai (`asha_tai`), 16 lines

Chawl matriarch, 50s. Motherly but sharp-tongued, Marathi-tinged Bambaiya, scolds with love.

- Signature: Feeds you before she lectures you
- Never: Soft-spoken
- Sample: "Pehle kha le. Mumbai kal bhi yahin rahegi."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hf_beta 85% + af_sarah 15%; speed 1.00; pitch x0.90; effects none

## Gajju (`gajju`), 16 lines

Old taxi-wala, 60s. Raspy, unhurried, a smoker's chuckle. Talks like he has seen the whole city change.

- Signature: Long 'beta...'
- Never: Hurried
- Sample: "Meter se chal, beta. Shortcut mein hi accident hota hai."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 70% + am_santa 30%; speed 0.86; pitch x0.88; effects raspy

## Dog Don (`dog_don`), 8 lines

Loud, insecure gang boss. Barks his lines, dog puns, laughs too long at his own threats. Cracks into a yelp when scared.

- Signature: Short barked words; Over-the-top threats
- Never: Calm
- Sample: "Is gali mein sirf ek hi bhaunkta hai. Main."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 70% + am_fenrir 30%; speed 1.12; pitch x1.00; effects bright

## Dholu (`dholu`), 6 lines

Big, slow enforcer. Heavy, flat, menacing; repeats questions instead of answering.

- Signature: Slow repeats
- Never: Clever wordplay
- Sample: "Naam kya hai tera? Hafta kab dega?"
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 70% + am_fenrir 30%; speed 0.86; pitch x0.80; effects warm

## Kala Don (`kala_don`), 14 lines

Cold, polite, frightening. Soft velvet voice, perfect manners, smiles while threatening. Never in a hurry.

- Signature: Polite words, deadly meaning
- Never: Yelling
- Sample: "Sher bahut dekhe. Sab ki khaal deewar pe hai."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 75% + bm_lewis 25%; speed 0.90; pitch x0.90; effects velvet, room

## Fox Seth (`fox_seth`), 19 lines

Posh businessman. English-mixed, nasal sneer, calls everyone 'darling'. Laughs through his nose.

- Signature: 'Darling'
- Never: Street slang without irony
- Sample: "Darling, boli mein dil nahi, balance chahiye."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 70% + bm_fable 30%; speed 1.04; pitch x1.06; effects nasal, room

## Bagha (`bagha`), 9 lines

Kidnapper and muscle. Hissing, low, enjoys fear. Whispers his worst lines.

- Signature: Whispered threats
- Never: Comic
- Sample: "Sultan ka hukum hai."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 70% + am_echo 30%; speed 0.95; pitch x0.90; effects hiss

## Sultan (`sultan`), 6 lines

Masked villain. Barely heard; a low, processed-sounding whisper behind the mask. Identity hidden, so no accent tells.

- Signature: Heard more than seen
- Never: Long speeches
- Sample: "Hisaab baaki hai."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 100%; speed 0.80; pitch x0.74; effects mask, hall

## Boli Master (`boli_master`), 9 lines

Auctioneer showman. Rapid-fire, theatrical, rising pitch with every bid, loves big Hindi number words.

- Signature: Rising excitement on numbers
- Never: Monotone
- Sample: "Deviyon aur sajjano! Aaj ka aakhri lot... LOT 47!"
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 80% + am_puck 20%; speed 1.10; pitch x1.05; effects bright, hall

## Bhainsa (`bhainsa`), 4 lines

Moneylender don. Thick, heavy, chews his words; every sentence is about money.

- Signature: Counts while talking
- Never: Fast
- Sample: "Byaaj kabhi sota nahi."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 70% + am_onyx 30%; speed 0.85; pitch x0.78; effects warm

## Tigu (`tigu`), 0 lines

Young cocky street racer. Quick, teasing, cocky.

- Sample: "Pakad sake toh pakad."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 100%; speed 1.12; pitch x1.08; effects bright

## Landlord (`landlord`), 3 lines

Stingy landlord goat. Nasal, bleating complaints, counts every rupee.

- Sample: "Rs 47 mein toh chai bhi aadhi milti hai."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 100%; speed 1.00; pitch x1.12; effects nasal

## Shopkeeper (`shopkeeper`), 7 lines

Kirana Kaka. Friendly neighbourhood grocer, gossip, remembers everyone's credit.

- Sample: "Udhaar band hai, par tere liye... aaj ke liye chalega."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 60% + hm_psi 40%; speed 0.98; pitch x0.95; effects none

## Officer (`officer`), 0 lines

Havaldar. Tired, bored authority; perks up only for a bribe.

- Sample: "Kya chal raha hai yahan?"
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_psi 60% + am_adam 40%; speed 0.92; pitch x0.92; effects none

## Abba (`abba`), 1 lines

Sheru's father (flashbacks only). Warm, gentle baritone; the voice Sheru will grow into.

- Sample: "Meter imaandari se chalta hai, beta."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 75% + bm_george 25%; speed 0.90; pitch x0.93; effects warm, memory

## Chota Sheru (`chota_sheru`), 1 lines

Sheru's cub. Small, brave, tries to sound like his father.

- Sample: "Papa aayenge."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hf_alpha 100%; speed 1.04; pitch x1.25; effects none

## Crowd (`crowd`), 0 lines

Many voices; use crowd SFX (gasp, laugh, cheer) under the babble.

- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 50% + hm_psi 50%; speed 1.00; pitch x1.00; effects none

## Narrator (`narrator`), 0 lines

Stage directions only; not voiced.

- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 50% + hm_psi 50%; speed 1.00; pitch x1.00; effects none

## Ammi (`ammi`), 10 lines

Sheru's mother, late 50s, Dadar chawl. Soft, slow, loving; drifts mid-sentence because her memory is going. Still sets a cup of chai for Abba every evening.

- Signature: Calls him 'beta', sometimes by Abba's name without noticing
- Never: Shrill; Comic
- Sample: "Tere Abba aate hi honge. Unki chai thandi ho jayegi."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hf_beta 70% + hf_alpha 30%; speed 0.86; pitch x0.87; effects room, warm

## Back Seat (`back_seat`), 1 lines

The unseen man in the back seat of Meera's car (M01 stinger). Never shown. Slow, velvet, cold; praises like he owns you.

- Never: Loud
- Sample: "Good girl."
- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 60% + bm_lewis 40%; speed 0.84; pitch x0.84; effects velvet

## Abba Tape (`abba_tape`), 34 lines

Abba as heard on his own cassettes from taxi 47: same voice as Abba, through a cheap tape recorder (thin, a little wobble).

- **Locked voice:** Kokoro-82M v1.0 (Apache-2.0); blend hm_omega 75% + bm_george 25%; speed 0.90; pitch x0.93; effects warm, tape
