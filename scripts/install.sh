#!/bin/bash
set -euo pipefail

# Usage: ./scripts/install.sh [--verify-only] [--local /path/to/dist]
# A local directory must contain the same archive and SHA256SUMS.txt as the release.
VERSION="2.3.1"
ARCHIVE="Solstice-$VERSION-macOS-universal.zip"
BASE_URL="https://github.com/Wjl-99/Solstice/releases/download/v$VERSION"
TARGET="/Applications/Solstice.app"
BUNDLE_ID="studio.solstice.wallpaper"
verify_only=false
local_dir=""
fail() { echo "Solstice: $*" >&2; exit 1; }
while [ "$#" -gt 0 ]; do
    case "$1" in
        --verify-only) verify_only=true ;;
        --local) [ "$#" -gt 1 ] && [ -n "$2" ] || fail "Missing release directory"
                 local_dir="$2"; shift ;;
        *) fail "Unknown argument: $1" ;;
    esac
    shift
done
[ "$(uname -s)" = Darwin ] || fail "Requires macOS 13 or later"
work="$(mktemp -d)"
stage=""
cleanup() {
    if [ -n "$stage" ] && [ -d "$stage" ]; then
        if [ -d "$stage/previous.app" ]; then
            if [ ! -e "$TARGET" ] && [ ! -L "$TARGET" ]; then
                mv "$stage/previous.app" "$TARGET" || echo "Previous installation kept at $stage/previous.app" >&2
            else
                echo "Previous installation kept at $stage/previous.app" >&2
            fi
        fi
        if [ ! -e "$stage/previous.app" ]; then rm -rf "$stage"; fi
    fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

for asset in "$ARCHIVE" SHA256SUMS.txt; do
    if [ -n "$local_dir" ]; then
        cp "$local_dir/$asset" "$work/$asset"
    else
        curl --proto '=https' --proto-redir '=https' --retry 3 --connect-timeout 15 \
            -fsSL "$BASE_URL/$asset" -o "$work/$asset"
    fi
done

expected="$(awk -v name="$ARCHIVE" 'NF==2 && $2==name {print $1}' "$work/SHA256SUMS.txt")"
[[ "$expected" =~ ^[0-9a-f]{64}$ ]] || fail "Missing or invalid release checksum"
(cd "$work" && printf '%s  %s\n' "$expected" "$ARCHIVE" | shasum -a 256 -c -)
ditto -x -k "$work/$ARCHIVE" "$work/unpacked"
bundle="$work/unpacked/Solstice.app"
verify_bundle() {
    local info="$1/Contents/Info.plist"
    [ -d "$1" ] && [ ! -L "$1" ] || fail "Invalid application bundle"
    [ "$(plutil -extract CFBundleIdentifier raw "$info")" = "$BUNDLE_ID" ] || fail "Unexpected application"
    [ "$(plutil -extract CFBundleShortVersionString raw "$info")" = "$VERSION" ] || fail "Unexpected version"
    [ "$(plutil -extract LSUIElement raw "$info")" = true ] || fail "Invalid menu bar configuration"
    codesign --verify --strict "$1"
}
verify_bundle "$bundle"
echo "Verified Solstice $VERSION."
if $verify_only; then exit 0; fi

# Never terminate unrelated processes, remove an unknown bundle, or clear quarantine.
if pgrep -U "$(id -u)" -x Solstice >/dev/null 2>&1; then
    fail "Quit Solstice from the menu bar before upgrading, then run this installer again."
fi
[ -w /Applications ] || fail "Move the verified app into Applications using Finder."
[ ! -L "$TARGET" ] || fail "Refusing to replace a symlink at $TARGET"
if [ -e "$TARGET" ]; then
    [ "$(plutil -extract CFBundleIdentifier raw "$TARGET/Contents/Info.plist")" = "$BUNDLE_ID" ] ||
        fail "A different application already exists at $TARGET"
fi

stage="$(mktemp -d /Applications/.solstice.XXXXXX)"
ditto "$bundle" "$stage/new.app"
verify_bundle "$stage/new.app"
if [ -d "$TARGET" ]; then mv "$TARGET" "$stage/previous.app"; fi
mv "$stage/new.app" "$TARGET"
if ! open -g "$TARGET"; then
    mv "$TARGET" "$stage/new.app"
    fail "Could not start Solstice. Check macOS Privacy & Security."
fi
if [ -d "$stage/previous.app" ]; then rm -rf "$stage/previous.app"; fi
echo "Installed Solstice $VERSION at $TARGET. Look for the sun in the menu bar."
