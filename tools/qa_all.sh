#!/bin/bash
# In-depth QA pass run at the end of every update (docs/DIRECTION_RULES.md §5).
# Runs independent steps in parallel (up to MAX_JOBS=4) with logs in /tmp/qa/<step>.log.
# Usage: tools/qa_all.sh [--render]   (--render also renders every cutscene shot)
G=${G:-$HOME/tools/godot}
export G
MAX_JOBS=${MAX_JOBS:-4}
QA_LOG_DIR=${QA_LOG_DIR:-/tmp/qa}
cd "$(dirname "$0")/.." || exit 1

# shellcheck source=tools/qa_lib.sh
source "tools/qa_lib.sh"
qa_init
qa_warmup

# Pre-register deterministic report display order.
for s in \
  01_parse 02_continuity 03_test_data 04_occupants \
  05_van_chase_play 05a_van_chase_idle \
  05b_radio_check 05c_police_car 05d_street_props 05e_sound_check 05f_sea_check \
  05g_street_life 05h_gang_turf 05i_stores 05j_quit_menu 05k_wheel_contact \
  05l_carjack 05m_world_map 05n_stingers 05o_pay_check 05p_ads_check \
  05q_boli_check 05r_wanted_v2 06_autoplay
do
  qa_register "$s"
done

# Queue fast checks and independent system tests first so long runs do not hold up the queue.
qa_enqueue "01_parse" \
  'bash tools/check_all.sh "$G"'

qa_enqueue "02_continuity" \
  'python3 tools/continuity_check.py' \
  '^CONTINUITY|^ERR'

qa_enqueue "03_test_data" \
  'timeout 300 "$G" --headless --path . res://tests/test_data.tscn' \
  'checks=|FAIL|ERROR'

qa_enqueue "04_occupants" \
  'timeout 300 "$G" --headless --path . res://tests/occupants.tscn' \
  'OCCUPANTS|CLIP|SUNK'

qa_enqueue "05b_radio_check" \
  'timeout 120 "$G" --headless --path . res://tests/radio_check.tscn' \
  'RADIO|ERROR'

qa_enqueue "05c_police_car" \
  'timeout 200 "$G" --headless --path . res://tests/police_car.tscn' \
  'POLICE_CAR'

qa_enqueue "05d_street_props" \
  'timeout 200 "$G" --headless --path . res://tests/street_props.tscn' \
  'PROPS'

qa_enqueue "05e_sound_check" \
  'timeout 200 "$G" --headless --path . res://tests/sound_check.tscn' \
  'SOUND'

qa_enqueue "05f_sea_check" \
  'timeout 200 "$G" --headless --path . res://tests/sea_check.tscn' \
  'SEA ok|SEA FAIL'

qa_enqueue "05g_street_life" \
  'timeout 300 "$G" --headless --path . res://tests/street_life.tscn' \
  'STREET '

qa_enqueue "05h_gang_turf" \
  'timeout 300 "$G" --headless --path . res://tests/gang_turf.tscn' \
  'GANG '

qa_enqueue "05i_stores" \
  'timeout 300 "$G" --headless --path . res://tests/stores.tscn' \
  'STORES '

qa_enqueue "05j_quit_menu" \
  'timeout 300 "$G" --headless --path . res://tests/quit_menu.tscn' \
  'QUITMENU (ok|FAIL)'

qa_enqueue "05k_wheel_contact" \
  'timeout 300 "$G" --headless --path . res://tests/wheel_contact.tscn' \
  'WHEELS (ok|FAIL)'

qa_enqueue "05l_carjack" \
  'subfail=0; for r in fight flee call photo; do CARJACK_FORCE="$r" timeout 120 "$G" --headless --path . res://tests/carjack.tscn || subfail=1; done; exit $subfail' \
  'CARJACK (ok|FAIL)'

qa_enqueue "05m_world_map" \
  'timeout 120 "$G" --headless --path . res://tests/world_map.tscn' \
  'MAP (ok|FAIL)'

qa_enqueue "05n_stingers" \
  'timeout 400 "$G" --headless --path . res://tests/stingers.tscn' \
  'STINGERS (ok|FAIL)|^  '

qa_enqueue "05o_pay_check" \
  'timeout 120 "$G" --headless --path . res://tests/pay_check.tscn' \
  'PAY (ok|FAIL)'

qa_enqueue "05p_ads_check" \
  'timeout 120 "$G" --headless --path . res://tests/ads_check.tscn' \
  'ADS (ok|FAIL)'

qa_enqueue "05q_boli_check" \
  'timeout 120 "$G" --headless --path . res://tests/boli_check.tscn' \
  'BOLI (ok|FAIL)'

qa_enqueue "05r_wanted_v2" \
  'timeout 120 "$G" --headless --path . res://tests/wanted_v2.tscn' \
  'WANTED_V2 (ok|FAIL)'

# Keep van chase runs and long autoplay as separate parallel jobs.
qa_enqueue "05_van_chase_play" \
  'FULL=1 FOLLOW=1 timeout 600 "$G" --headless --path . res://tests/van_chase.tscn' \
  'REACHED|FAIL'

qa_enqueue "05a_van_chase_idle" \
  'FULL=1 timeout 600 "$G" --headless --path . res://tests/van_chase.tscn' \
  'REACHED|FAIL'

qa_enqueue "06_autoplay" \
  'STOP_AFTER=M24 timeout 1800 "$G" --headless --path . res://tests/autoplay.tscn' \
  'AUTOPLAY|\[bot\] DONE|SCRIPT ERROR'

qa_wait_all

if [ "${1:-}" = "--render" ]; then
  qa_register "07_render"
  qa_enqueue "07_render" \
    'rm -rf /tmp/cineqa && mkdir -p /tmp/cineqa && CINE_QA_DIR=/tmp/cineqa timeout 5600 xvfb-run -a -s "-screen 0 960x540x24" "$G" --rendering-driver opengl3 --path . --resolution 960x540 res://tests/autoplay.tscn; rc=$?; echo "frames: $(ls /tmp/cineqa 2>/dev/null | wc -l)  (review them all)"; exit $rc' \
    'AUTOPLAY|SCRIPT ERROR|^frames:'
  qa_wait_all
fi

qa_report
exit $?
