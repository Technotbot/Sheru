# Content guide

Everything the player sees in the story is data in `data/`. You can add missions, places and vehicles without writing code.

## Missions

One JSON file per mission in `data/missions/`. Fields:

| Field | Meaning |
|---|---|
| `id`, `order`, `chapter`, `title` | Identity and sort order. `chapter: 0` shows "Prologue". |
| `requires` | Mission ids that must be done first. `requires_flags` works the same with flags. |
| `start_anchor` | Where the yellow contact marker appears. Not needed when `auto_start` is true. |
| `auto_start` | Starts by itself when it becomes available (P0, M01). |
| `oneliner` | Sheru's line shown on the TADBAN mission-passed screen (the share card). |
| `rewards` | `cash`, `flags`, `unlocks`, `contacts`, `standing` {faction: delta}, `items`, `safehouse`, `chapter`, `story_month`. Applied once. |
| `on_quit` | Actions run if the player quits the mission from the fail screen. |
| `no_tadban` | Skip the mission-passed screen (used by the prologue). |
| `steps` | Ordered list of steps (below). |

Text can use `{cast_id}` tokens (for example `{sheru}`, `{fox_seth}`). They are replaced with the active cast's names, so a cast swap renames every line.

### Step types

| type | What it does | Main fields |
|---|---|---|
| `act` | Run actions instantly | `do: [actions]`, `time` |
| `cutscene` | Cinematic with shots and subtitles | `beats` |
| `say` | Subtitles while the player keeps control (phone calls, car talk) | `lines: [{speaker, text}]` |
| `objective` | Show objective text | `text` |
| `goto` | Reach an anchor | `anchor`, `radius`, `in_vehicle` ("any" or an actor id), `on_foot`, `stop` |
| `enter_vehicle` | Get into a mission vehicle (also watches it for damage) | `vehicle` |
| `watch` | Fail if a vehicle breaks or an actor is left behind | `vehicle`, `actor`, `max_distance`, `clear` |
| `brawl` | Fist fight until all enemies are down | `enemies: [{cast, anchor, count, health, damage}]` |
| `collect` | Visit anchors and press E | `anchors`, `prompt`, `lines` {anchor: line}, `remove_prop` |
| `carry` | Porter work, from → to, N times | `from`, `to`, `count`, `pay_each` |
| `mash` | Tap fast to fill a bar | `presses`, `time`, `drain`, `opponent`, `must_win` |
| `timing` | Stop the needle in the green zone | `rounds`, `zone`, `speed` |
| `boli` | Auction battle with picked replies | `rounds: [{rival, rival_line, prompt, options, reactions}]` |
| `passenger` | Pick someone up and drive them | `actor`, `anchor`, `time`, `lines`, `careful_bonus` |
| `chase` | Follow a driving vehicle | `target`, `anchor`, `lose_distance`, `cannot_fail` |
| `escort` | Walk somewhere with an actor following | `actor`, `anchor`, `max_distance` |
| `timer` / `stop_timer` | Mission countdown | `time`, `fail` |
| `pay` / `charge` | Add or take money (`charge` never blocks the story) | `amount`, `reason` |
| `checkpoint` | Retry point. `retry_at` = anchor to respawn at | |
| `followers` | Set Chintu's follower count | `count`, `toast` |
| `unlock_chashma`, `save` | One-offs | |

A new step type is one `_step_<name>(st)` function in `missions/mission_runner.gd`.

### Actions (inside `act` steps and cutscene beats)

`spawn` (+`cast`, `anchor`, `offset` [x,z], `face`, `pose`, `outfit`, `role`), `despawn`, `walk` (+`to`, `time`), `face` (+`target`), `pose` (+`actor`), `glasses` (+`on`), `outfit` (+`actor`; `white_suit` or `default`), `slowmo`, `fade` (`in`/`out`, `fade_time`), `title` (+`sub`), `hide_title`, `weather` (`clear`/`rain`), `hour`, `teleport` (+`anchor`, `face_anchor`), `vehicle` (+`class`, `color`, `anchor`, `face_anchor`), `seat` (+`in`), `unseat` (+`from`), `drive` (+`to`, `speed`), `follow`, `idle`, `shake`, `flash`, `cash`, `sting` (`tadban`, `chashma`), `flag`, `traffic` (true/false), `wanted`, `followers`.

### Cutscene beats

```json
{"shot": {"type": "closeup", "a": "sheru"},
 "line": {"speaker": "sheru", "text": "Main Bhai nahi hoon. Abhi sirf {sheru} hoon."},
 "do": [{"slowmo": 0.6}], "time": 3.0}
```

Shot types: `closeup`, `medium`, `over_shoulder` (a, b), `two_shot` (a, b), `wide` (anchor, dist, height, yaw), `establishing` (anchor), `low_hero`, `orbit`, `track` (offset), `custom` (anchor, offset, offset_end, look). Add `side: -1` to flip sides. Every shot slowly pushes in. The beat length comes from the line length unless `time` is set. Players can skip with the Skip button. Speaker `narrator` shows italic-style narration with no name.

### Check your mission

Run `godot --headless --path . res://tests/test_data.tscn`. It checks every anchor, cast id, speaker, step type and actor reference. Then run `tests/autoplay.tscn` to have the bot play through it.

## Places (anchors)

`data/world/anchors.json`: `"ID": {"pos": [x, z], "zone": "Z05", "kind": "story", "label": "...", "prop": "stall"}`. North is −Z, units are metres. Props: bench, taxi_stand, stall, stall_phone, door, crates, shelter, dhaba, debris, hospital, police, tea_stall, food_stall.

## Zones, vehicles, items, shops, safehouses, jobs

`zones.json`, `vehicles.json`, `items.json`, `shops.json`, `safehouses.json` and `jobs.json`. Items in the categories firearm, ammo, explosive, projectile or mounted_weapon can never be granted in Part I (`WeaponPolicy`).

## Content packs (updates)

Put a folder in `data/packs/<pack_name>/` with any of the same files (and a `missions/` folder). Pack entries merge over the base data, so a new chapter, zone or vehicle can ship as a pack.

## Cast swap

`data/cast.json` has two sets: `reel` (Sheru Bhai reel characters) and `original` (fallback names and colours). Set `active_cast_set` in `data/config.json`. Missions, saves and code use stable ids (`sheru`, `sandu`...) and never display names.
