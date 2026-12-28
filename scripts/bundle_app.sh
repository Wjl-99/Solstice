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
<key>CFBundleVersion</key><string>6</string>
<key>CFBundleShortVersionString</key><string>2.3.1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSCalendarsUsageDescription</key><string>Solstice 仅以只读方式读取今日日历日程，用于桌面微件展示以及自动识别生日与纪念日限定氛围。</string>
<key>NSCalendarsFullAccessUsageDescription</key><string>Solstice 仅以只读方式读取今日日历日程，用于桌面微件展示以及自动识别生日与纪念日限定氛围。</string>
</dict></plist>
PLIST
mkdir -p "$app/Contents/Resources"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp Sources/Solstice/manifest.json "$app/Contents/Resources/manifest.json"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
