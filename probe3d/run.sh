#!/usr/bin/env bash
# Съёмка кадра пробы 3D на программном Vulkan (lavapipe / Mesa llvmpipe) или на видеокарте.
# Пример: probe3d/run.sh region /tmp/region.png [--measure]
set -e
here="$(cd "$(dirname "$0")" && pwd)"
view="$1"; out="$2"; shift 2
exec godot --path "$here" --rendering-driver vulkan --resolution 1280x720 -- --view="$view" --screenshot="$out" "$@"
