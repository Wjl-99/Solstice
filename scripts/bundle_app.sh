#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${SOLSTICE_OUTPUT_DIR:-$PWD}/Solstice.app"
swift build -c release -Xswiftc -gnone
bin="$(swift build -c release --show-bin-path)"
mkdir -p "$app/Contents/MacOS"
install -S -m 755 "$bin/Solstice" "$app/Contents/MacOS/Solstice"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>studio.solstice.wallpaper</string>
<key>CFBundleExecutable</key><string>Solstice</string>
<key>CFBundleName</key><string>Solstice</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>2.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
mkdir -p "$app/Contents/Resources"
cp LICENSE "$app/Contents/Resources/LICENSE"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
