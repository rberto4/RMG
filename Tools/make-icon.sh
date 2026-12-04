#!/bin/zsh
# Rigenera Resources/AppIcon.icns da icon_controller.png (controller su riquadro viola).
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swiftc -O Tools/make-icon.swift -o "$TMP/make-icon"
"$TMP/make-icon" icon_controller.png "$TMP/icon1024.png"
SET="$TMP/AppIcon.iconset"
mkdir -p "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon1024.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d "$TMP/icon1024.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
sips -z 512 512 "$TMP/icon1024.png" --out docs/icon.png >/dev/null
echo "Creata Resources/AppIcon.icns"
