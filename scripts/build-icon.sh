#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temporary=$(mktemp -d)
trap 'rm -rf "$temporary"' EXIT
setdir="$temporary/AppIcon.iconset"
mkdir "$setdir"
for points in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if [[ $scale == 2 ]]; then suffix="@2x"; fi
    rsvg-convert -w "$((points * scale))" assets/AppIcon.svg \
      -o "$setdir/icon_${points}x${points}${suffix}.png"
  done
done
iconutil -c icns "$setdir" -o Sources/minimon/Resources/AppIcon.icns
