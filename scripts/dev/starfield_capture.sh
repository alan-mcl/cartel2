#!/usr/bin/env bash
# Capture starfield presets / systems and run a parallax probe.
# Needs a display (not part of CI). Writes PNGs under user://starfield_captures/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT="${GODOT:-$HOME/opt/Godot_v4.7.2-stable_linux.x86_64}"

if [[ ! -x "$GODOT" ]]; then
	echo "ERROR: Godot not found at $GODOT (set GODOT env var)" >&2
	exit 1
fi

exec "$GODOT" --path "$ROOT" --windowed --resolution 1920x1080 \
	--script res://scripts/dev/starfield_capture.gd "$@"
