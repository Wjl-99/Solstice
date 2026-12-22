#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
work="$(mktemp -d "$PWD/dist/package.XXXXXX")"
trap 'rm -rf "$work"' EXIT
SOLSTICE_OUTPUT_DIR="$work" ./scripts/bundle_app.sh
app="$work/Solstice.app"
exe="$app/Contents/MacOS/Solstice"
for arch in arm64 x86_64; do
    swift build -c release --arch "$arch" -Xswiftc -gnone
    bin="$(swift build -c release --arch "$arch" --show-bin-path)"
    cp "$bin/Solstice" "$work/$arch"
done
lipo -create "$work/arm64" "$work/x86_64" -output "$exe"
strip -S "$exe"
lipo "$exe" -verify_arch arm64 x86_64
codesign --force --sign - "$app"
codesign --verify --strict "$app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
archive="Solstice-$version-macOS-universal.zip"
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$app" "$work/$archive"
ditto -x -k "$work/$archive" "$work/unpacked"
codesign --verify --strict "$work/unpacked/Solstice.app"
mv "$work/$archive" dist/
cd dist
shasum -a 256 "$archive" > SHA256SUMS.txt
cat SHA256SUMS.txt
