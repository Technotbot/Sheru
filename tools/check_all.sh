#!/bin/bash
# Parse-check every GDScript file headlessly. Usage: tools/check_all.sh [godot_bin]
G=${1:-$HOME/tools/godot}
cd "$(dirname "$0")/.."
fail=0
for f in $(find . -name "*.gd" -not -path "./.godot/*" -not -path "./addons/*"); do
  out=$(timeout 60 "$G" --headless --path . --check-only -s "${f#./}" 2>&1 | grep -E "SCRIPT ERROR|Parse Error" | grep -v "Failed to compile depended scripts" | grep -vE "Identifier not found: (Events|Registry|Settings|GameState|WeaponPolicy|Economy|Clock|Wanted|Missions|Jobs|SaveSystem|AdService|Analytics|Cutscenes|Audio|Music)" )
  if [ -n "$out" ]; then echo "== $f"; echo "$out" | head -8; fail=1; fi
done
exit $fail
