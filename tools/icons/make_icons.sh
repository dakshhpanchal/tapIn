#!/usr/bin/env bash
# Draws the launcher PNGs from mark-on-dark.svg. The adaptive icon, the themed
# icon and the notification icon are vector drawables with the same paths, and
# the logo inside the app is drawn by TapInLogo.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
res="$here/../../android/app/src/main/res"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

mark=$(grep -o '<path.*/>' "$here/mark-on-dark.svg")
cat > "$tmp/icon.svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 192 192">
<rect x="8" y="8" width="176" height="176" rx="40" fill="#0E0E11"/>
<g transform="translate(40 47) scale(1.12)">$mark</g></svg>
SVG

for d in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  inkscape "$tmp/icon.svg" -w "${d#*:}" -h "${d#*:}" \
    -o "$res/mipmap-${d%%:*}/ic_launcher.png" >/dev/null 2>&1
done
