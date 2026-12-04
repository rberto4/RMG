#!/bin/zsh
# Crea build/RMG-<versione>.dmg (RMG.app + collegamento ad Applicazioni) per le Release di GitHub.
# Non installa niente e non tocca la RMG in uso. La firma è ad-hoc (niente Developer ID):
# al primo avvio macOS chiede di confermare in Impostazioni di Sistema → Privacy e sicurezza.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${1:-0.1}"
export VERSION NO_INSTALL=1
./make-app.sh

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto build/RMG.app "$STAGE/RMG.app"
ln -s /Applications "$STAGE/Applicazioni"

DMG="build/RMG-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -quiet -volname "RMG $VERSION" -srcfolder "$STAGE" -fs APFS -format ULFO -ov "$DMG"
shasum -a 256 "$DMG" | tee "$DMG.sha256"
echo "Creata: $DMG"
