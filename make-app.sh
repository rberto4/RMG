#!/bin/zsh
# Compila RMG in Release, crea build/RMG.app e la installa in ~/Applications.
# Con NO_INSTALL=1 crea solo build/RMG.app (lo usa make-dmg.sh).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/RMG"

APP="build/RMG.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/RMG"
# Lettore dei controller: Intel, come la libreria del motore che carica (gira con Rosetta).
clang -arch x86_64 -O2 -Wall -mmacosx-version-min=27.0 -o "$APP/Contents/MacOS/rmg-controller" Helpers/rmg-controller.c
[ -d Resources ] && cp -R Resources/. "$APP/Contents/Resources/"

VERSION="${VERSION:-0.1}"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>local.rmg.app</string>
    <key>CFBundleName</key><string>RMG</string>
    <key>CFBundleDisplayName</key><string>RMG</string>
    <key>CFBundleExecutable</key><string>RMG</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>it</string><string>es</string><string>fr</string></array>
    <key>LSMinimumSystemVersion</key><string>27.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP"

[ "${NO_INSTALL:-0}" = 1 ] && { echo "Creata: $APP"; exit 0; }

mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/RMG.app"
ditto "$APP" "$HOME/Applications/RMG.app"
echo "Installata: $HOME/Applications/RMG.app"
