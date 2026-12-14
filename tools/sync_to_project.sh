#!/bin/bash
# Copy the project (with git history) to the shared project folder.
SRC="$(cd "$(dirname "$0")/.." && pwd)"
DST=/mnt/project-files/sheru-game
mkdir -p "$DST"
cd "$SRC" && tar --exclude=.godot -cf - . | (cd "$DST" && tar -xf -)
echo "synced to $DST"
