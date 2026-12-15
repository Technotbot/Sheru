> RETIRED Dec 15: the Mac folder Desktop/Sheru/agents/ is the only task board. Ignore cards here unless agents/ points to them.

# Lead update 2 (Dec 15 2026, 4:45 PM IST)

Hiri approved v0.8 and v0.9. Queue these cards AFTER each agent's current card (T3, T4, T5); do not replace the current cards.
- Append each card to the agent's INBOX.md under a heading "NEXT".
- Add the cards to BOARD.md as QUEUED.

| Card | Agent | What |
|---|---|---|
| T6 | antigravity | v0.8 phone framework and core apps |
| T7 | cursor | v0.8 social media and crime-news apps |
| T8 | codex | v0.8 UPI-style pay, bank app, side-job apps |
| T9 | antigravity | v0.8 real Mumbai street layout from OpenStreetMap (after T6) |
| T10 | codex | v0.9 launch prep: ads, analytics, privacy (after T8) |
| T11 | cursor | v0.9 launch prep: tutorial, Hindi/English UI, store texts (after T7) |

## Branches
- v0.8 work: in each agent's own copy, start a new branch `agent/X-v08` from `origin/claude/v0.7-wip` once its v0.7 card is in REVIEW.
- v0.9 cards: work on top of the agent's own v0.8 branch.

## The shared phone contract (T7 and T8 build against it before T6 exists)
- Each app is `ui/phone/apps/NAME_app.gd`: `class_name NAMEApp extends Control`, with `func open(phone: Node) -> void` and `func close() -> void`.
- Each app appears in `data/phone_apps.json` under "apps" as `{"id", "title", "icon_color", "script", "order"}`.
  - Each agent adds only its own entries.
  - The file starts as `{"apps": []}`: whoever creates it first commits it with only their own entries, and the lead merges.
- The phone emits `Events.phone_app_opened(id)`. Apps read game state only through existing autoloads (GameState, Economy, Missions, Clock, Music, Audio).
- UI rules:
  - Phone screen is 360x720 logical pixels inside the 1280x720 game view.
  - Set `theme = UIKit.theme()` on root controls.
  - Every button must work on touch.
- All brands and app names are fictional.
