#!/bin/bash
# In-depth QA pass run at the end of every update (docs/DIRECTION_RULES.md §5).
# Usage: tools/qa_all.sh [--render]   (--render also renders every cutscene shot)
G=${G:-$HOME/tools/godot}
cd "$(dirname "$0")/.."
fail=0
step() { echo; echo "=== $1"; }
step "1. script parse check";       bash tools/check_all.sh "$G" || fail=1
step "2. story continuity lint";    python3 tools/continuity_check.py | grep -v "^WARN" || fail=1
step "3. data + save/load tests";   timeout 300 "$G" --headless --path . res://tests/test_data.tscn 2>&1 | grep -E "checks=|FAIL|ERROR" | head -20; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "4. vehicle occupants";        timeout 300 "$G" --headless --path . res://tests/occupants.tscn 2>&1 | grep -E "OCCUPANTS|CLIP|SUNK"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5. van chase, real play";     FULL=1 FOLLOW=1 timeout 600 "$G" --headless --path . res://tests/van_chase.tscn 2>&1 | grep -E "REACHED|FAIL"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5a. van chase, player idle"; FULL=1 timeout 600 "$G" --headless --path . res://tests/van_chase.tscn 2>&1 | grep -E "REACHED|FAIL"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5b. radio + music check";   timeout 120 "$G" --headless --path . res://tests/radio_check.tscn 2>&1 | grep -E "RADIO|ERROR"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5c. police vs parked car";  timeout 200 "$G" --headless --path . res://tests/police_car.tscn 2>&1 | grep -E "POLICE_CAR"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5d. loose street props";    timeout 200 "$G" --headless --path . res://tests/street_props.tscn 2>&1 | grep -E "PROPS"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5e. sound physics check";   timeout 200 "$G" --headless --path . res://tests/sound_check.tscn 2>&1 | grep -E "SOUND"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5f. sea: floating + sinking"; timeout 200 "$G" --headless --path . res://tests/sea_check.tscn 2>&1 | grep -E "SEA ok|SEA FAIL"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5g. street life";              timeout 300 "$G" --headless --path . res://tests/street_life.tscn 2>&1 | grep -E "STREET "; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5h. gang turf";                timeout 300 "$G" --headless --path . res://tests/gang_turf.tscn 2>&1 | grep -E "GANG "; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5i. stores";                    timeout 300 "$G" --headless --path . res://tests/stores.tscn 2>&1 | grep -E "STORES "; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5j. save + back to menu";      timeout 300 "$G" --headless --path . res://tests/quit_menu.tscn 2>&1 | grep -E "QUITMENU (ok|FAIL)"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5k. tyres on the road";       timeout 300 "$G" --headless --path . res://tests/wheel_contact.tscn 2>&1 | grep -E "WHEELS (ok|FAIL)"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5l. carjack + owner reactions"; for r in fight flee call photo; do CARJACK_FORCE=$r timeout 120 "$G" --headless --path . res://tests/carjack.tscn 2>&1 | grep -E "CARJACK (ok|FAIL)"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1; done
step "5m. full city map (pause, centre on player, tap waypoint, GPS route, zoom, close)"; timeout 120 "$G" --headless --path . res://tests/world_map.tscn 2>&1 | grep -E "MAP (ok|FAIL)"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5n. story v3: episode stingers, next-episode card, recap, Abba's tapes, theory board"; timeout 400 "$G" --headless --path . res://tests/stingers.tscn 2>&1 | grep -E "STINGERS (ok|FAIL)|^  "; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5o. PaisaPay ledger & bank check"; timeout 120 "$G" --headless --path . res://tests/pay_check.tscn 2>&1 | grep -E "PAY (ok|FAIL)"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5p. Privacy, consent analytics & ads rules"; timeout 120 "$G" --headless --path . res://tests/ads_check.tscn 2>&1 | grep -E "ADS (ok|FAIL)"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5q. Boli v2 auction, bluff & scale check"; timeout 120 "$G" --headless --path . res://tests/boli_check.tscn 2>&1 | grep -E "BOLI (ok|FAIL)"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "5r. Wanted v2 heat, witnesses & search"; timeout 120 "$G" --headless --path . res://tests/wanted_v2.tscn 2>&1 | grep -E "WANTED_V2 (ok|FAIL)"; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
step "6. story autoplay P0..M24";   STOP_AFTER=M24 timeout 1800 "$G" --headless --path . res://tests/autoplay.tscn 2>&1 | grep -E "AUTOPLAY|\[bot\] DONE|SCRIPT ERROR" | head -30; [ ${PIPESTATUS[0]} -eq 0 ] || fail=1
if [ "$1" == "--render" ]; then
  step "7. render every cutscene shot to /tmp/cineqa"
  rm -rf /tmp/cineqa; mkdir -p /tmp/cineqa
  CINE_QA_DIR=/tmp/cineqa timeout 5600 xvfb-run -a -s "-screen 0 960x540x24" "$G" --rendering-driver opengl3 --path . --resolution 960x540 res://tests/autoplay.tscn 2>&1 | grep -E "AUTOPLAY|SCRIPT ERROR" | head
  echo "frames: $(ls /tmp/cineqa | wc -l)  (review them all)"
fi
echo; [ $fail -eq 0 ] && echo "QA PASS" || echo "QA FAIL"
exit $fail
