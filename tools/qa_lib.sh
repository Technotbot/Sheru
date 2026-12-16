#!/bin/bash
# Shared parallel runner, portable timeout, and summary reporter for tools/qa_*.sh.
# Works in plain bash 3.2+ on macOS and Linux.

MAX_JOBS=${MAX_JOBS:-4}
QA_LOG_DIR=${QA_LOG_DIR:-/tmp/qa}

QA_STEPS=()
QA_FILTERS=()
QA_ACTIVE=""
QA_BIN_DIR="$QA_LOG_DIR/.bin"

qa_init() {
  rm -rf "$QA_LOG_DIR"
  mkdir -p "$QA_LOG_DIR" "$QA_LOG_DIR/home"

  # macOS lacks GNU timeout by default; provide a portable PATH fallback so
  # child scripts (e.g. tools/check_all.sh) also work cleanly without coreutils.
  if ! command -v timeout >/dev/null 2>&1; then
    mkdir -p "$QA_BIN_DIR"
    if command -v gtimeout >/dev/null 2>&1; then
      cat > "$QA_BIN_DIR/timeout" <<'EOF'
#!/bin/bash
exec gtimeout "$@"
EOF
    else
      cat > "$QA_BIN_DIR/timeout" <<'EOF'
#!/bin/bash
exec python3 -c '
import subprocess, sys
sec = float(sys.argv[1])
try:
    sys.exit(subprocess.run(sys.argv[2:], timeout=sec).returncode)
except subprocess.TimeoutExpired:
    sys.exit(124)
' "$@"
EOF
    fi
    chmod +x "$QA_BIN_DIR/timeout"
    PATH="$QA_BIN_DIR:$PATH"
    export PATH
  fi
}

qa_wait_slot() {
  while :; do
    local alive=""
    local count=0
    local entry pid sid
    for entry in $QA_ACTIVE; do
      pid=${entry%%:*}
      sid=${entry#*:}
      if [ -f "$QA_LOG_DIR/$sid.meta" ] || ! kill -0 "$pid" 2>/dev/null; then
        wait "$pid" 2>/dev/null || true
      else
        alive="$alive $entry"
        count=$((count + 1))
      fi
    done
    QA_ACTIVE="$alive"
    if [ "$count" -lt "$MAX_JOBS" ]; then
      break
    fi
    sleep 0.2
  done
}

# Usage: qa_register <step_id>
# Pre-registers deterministic display order for the final summary table.
qa_register() {
  QA_STEPS[${#QA_STEPS[@]}]="$1"
  QA_FILTERS[${#QA_FILTERS[@]}]=""
}

# Usage: qa_warmup
# Runs serial Godot asset import before parallel jobs to prevent .godot/ races.
qa_warmup() {
  local sid="00_import"
  local log="$QA_LOG_DIR/$sid.log"
  local meta="$QA_LOG_DIR/$sid.meta"
  local t0 t1 dt rc st

  qa_register "$sid"
  echo "=== [start] $sid"
  t0=$(date +%s)
  timeout 600 "$G" --headless --path . --import > "$log" 2>&1
  rc=$?
  t1=$(date +%s)
  dt=$((t1 - t0))
  if [ "$rc" -eq 0 ]; then
    st="PASS"
  else
    st="FAIL"
  fi
  printf "%s\t%s\t%s\n" "$st" "$dt" "$rc" > "$meta"
  if [ "$rc" -ne 0 ]; then
    qa_report
    exit 1
  fi
}

_qa_set_filter() {
  local sid=$1
  local flt=$2
  local i=0
  while [ "$i" -lt "${#QA_STEPS[@]}" ]; do
    if [ "${QA_STEPS[$i]}" = "$sid" ]; then
      QA_FILTERS[$i]="$flt"
      return 0
    fi
    i=$((i + 1))
  done
  QA_STEPS[${#QA_STEPS[@]}]="$sid"
  QA_FILTERS[${#QA_FILTERS[@]}]="$flt"
}

# Usage: qa_enqueue <step_id> <bash_cmd> [grep_highlight_regex]
# Launches <bash_cmd> in the MAX_JOBS worker pool and writes full output to $QA_LOG_DIR/<step_id>.log.
qa_enqueue() {
  local sid=$1
  local cmd=$2
  local filter=${3:-}
  local log="$QA_LOG_DIR/$sid.log"
  local meta="$QA_LOG_DIR/$sid.meta"
  local job_home="$QA_LOG_DIR/home/$sid"

  _qa_set_filter "$sid" "$filter"
  qa_wait_slot
  mkdir -p "$job_home/.local/share" "$job_home/.config"
  echo "=== [start] $sid"

  (
    export XDG_DATA_HOME="$job_home/.local/share"
    export XDG_CONFIG_HOME="$job_home/.config"
    if [ "$(uname -s)" = "Darwin" ]; then
      export HOME="$job_home"
    fi
    t0=$(date +%s)
    bash -c "$cmd" > "$log" 2>&1
    rc=$?
    t1=$(date +%s)
    dt=$((t1 - t0))
    if [ "$rc" -eq 0 ]; then
      st="PASS"
    else
      st="FAIL"
    fi
    printf "%s\t%s\t%s\n" "$st" "$dt" "$rc" > "$meta"
    exit "$rc"
  ) &
  local pid=$!
  QA_ACTIVE="$QA_ACTIVE $pid:$sid"
}

qa_wait_all() {
  local entry pid
  for entry in $QA_ACTIVE; do
    pid=${entry%%:*}
    wait "$pid" 2>/dev/null || true
  done
  QA_ACTIVE=""
}

qa_report() {
  local fail=0
  local i=0
  local sid flt meta log st dt rc

  echo
  echo "=== Key step output ==="
  while [ "$i" -lt "${#QA_STEPS[@]}" ]; do
    sid="${QA_STEPS[$i]}"
    flt="${QA_FILTERS[$i]}"
    log="$QA_LOG_DIR/$sid.log"
    if [ -n "$flt" ] && [ -s "$log" ]; then
      echo "--- $sid ---"
      grep -E "$flt" "$log" | head -n 20 || true
    fi
    i=$((i + 1))
  done

  echo
  printf "%-22s %-6s %8s  %s\n" "STEP" "STATUS" "SECONDS" "LOG"
  printf "%-22s %-6s %8s  %s\n" "----------------------" "------" "--------" "------------------------------"

  for sid in "${QA_STEPS[@]}"; do
    meta="$QA_LOG_DIR/$sid.meta"
    log="$QA_LOG_DIR/$sid.log"
    if [ -f "$meta" ]; then
      IFS=$'\t' read -r st dt rc < "$meta"
    else
      st="FAIL"
      dt="0"
      rc="1"
    fi
    printf "%-22s %-6s %7ss  %s\n" "$sid" "$st" "$dt" "$log"
    if [ "$st" != "PASS" ]; then
      fail=1
    fi
  done

  if [ "$fail" -ne 0 ]; then
    echo
    echo "=== Failing step tails ==="
    for sid in "${QA_STEPS[@]}"; do
      meta="$QA_LOG_DIR/$sid.meta"
      log="$QA_LOG_DIR/$sid.log"
      IFS=$'\t' read -r st dt rc < "$meta" 2>/dev/null || st="FAIL"
      if [ "$st" != "PASS" ]; then
        echo "--- $sid (exit ${rc:-1}, $log) ---"
        tail -n 20 "$log" 2>/dev/null || echo "(no log)"
      fi
    done
  fi

  echo
  if [ "$fail" -eq 0 ]; then
    echo "QA PASS"
  else
    echo "QA FAIL"
  fi
  return "$fail"
}
