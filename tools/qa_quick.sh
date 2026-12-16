#!/bin/bash
# Quick QA pass (~5 minutes): parse check, story continuity, test_data, and each system test once.
# Usage: tools/qa_quick.sh
G=${G:-$HOME/tools/godot}
export G
MAX_JOBS=${MAX_JOBS:-4}
QA_LOG_DIR=${QA_LOG_DIR:-/tmp/qa}
cd "$(dirname "$0")/.." || exit 1

# shellcheck source=tools/qa_lib.sh
source "tools/qa_lib.sh"
qa_init
qa_warmup

qa_enqueue "01_parse" \
  'bash tools/check_all.sh "$G"'

qa_enqueue "02_continuity" \
  'python3 tools/continuity_check.py' \
  '^CONTINUITY|^ERR'

qa_enqueue "03_test_data" \
  'timeout 300 "$G" --headless --path . res://tests/test_data.tscn' \
  'checks=|FAIL|ERROR'

qa_enqueue "04_stores" \
  'timeout 300 "$G" --headless --path . res://tests/stores.tscn' \
  'STORES '

qa_enqueue "05_pay_check" \
  'timeout 120 "$G" --headless --path . res://tests/pay_check.tscn' \
  'PAY (ok|FAIL)'

qa_enqueue "06_ads_check" \
  'timeout 120 "$G" --headless --path . res://tests/ads_check.tscn' \
  'ADS (ok|FAIL)'

qa_enqueue "07_boli_check" \
  'timeout 120 "$G" --headless --path . res://tests/boli_check.tscn' \
  'BOLI (ok|FAIL)'

qa_enqueue "08_wanted_v2" \
  'timeout 120 "$G" --headless --path . res://tests/wanted_v2.tscn' \
  'WANTED_V2 (ok|FAIL)'

qa_enqueue "09_carjack" \
  'subfail=0; for r in fight flee call photo; do CARJACK_FORCE="$r" timeout 120 "$G" --headless --path . res://tests/carjack.tscn || subfail=1; done; exit $subfail' \
  'CARJACK (ok|FAIL)'

qa_enqueue "10_world_map" \
  'timeout 120 "$G" --headless --path . res://tests/world_map.tscn' \
  'MAP (ok|FAIL)'

qa_enqueue "11_quit_menu" \
  'timeout 300 "$G" --headless --path . res://tests/quit_menu.tscn' \
  'QUITMENU (ok|FAIL)'

qa_enqueue "12_wheel_contact" \
  'timeout 300 "$G" --headless --path . res://tests/wheel_contact.tscn' \
  'WHEELS (ok|FAIL)'

qa_wait_all
qa_report
exit $?
