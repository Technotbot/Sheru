# T6 (Antigravity): v0.8 phone framework + core apps

## Files you own
- New: ui/phone/phone.gd, ui/phone/home_screen.gd, ui/phone/apps/{contacts,chats,camera,maps,music,notes,settings}_app.gd, data/phone_apps.json (core entries), data/chats.json.
- Small hooks only: ui/hud.gd (phone button), scenes/main.gd (open/close the phone with "P" or the HUD button), autoload/events.gd (new signals).

## Build
- **Phone:** slides up, pauses nothing (the world keeps running), back button, home screen grid from data/phone_apps.json.
- **Contacts + chats:** story characters text Sheru after missions.
  - data/chats.json holds messages keyed by mission id, sent when Missions completes that id.
  - Gang threats, and Ammi's notes as text.
  - Unread badge on the home screen.
- **Camera:** photo mode (hide the HUD, free orbit around Sheru, 3 filters with a simple ColorRect shader overlay) and selfie mode (camera in front of Sheru, he does pose "chashma").
  - Photos save to user://photos/.
  - Story clue photos also set the clue flags that already exist in data/theory_board.json.
- **Maps:** opens the existing full map (ui/world_map.gd), plus a "Nearby" list (chai, garage, hospital, chowki) from anchors kinds. Tap = set a waypoint with Minimap.set_waypoint.
- **Music:** plays the radio stations (Music autoload, data/radio.json) on foot.
- **Notes:** opens the existing StoryBoard (ui/story_board.gd) and lists Abba's tapes found.
- **Settings:** wallpaper (4 colours) and ringtone choice saved in GameState.

## Done when
- REPORT.md lists the new files, how to open the phone, and anything the lead must test on screen.
- Any new spoken lines are listed for voicing (chats are text only, so likely none).
