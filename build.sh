#!/bin/bash
# Builds VolumeDeck.app. --install: installs it to ~/Applications and opens it.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/VolumeDeck.app"

# Signing identity: VOLUMEDECK_SIGN_ID if set, otherwise the first "Apple Development" identity in the keychain.
SIGN_ID="${VOLUMEDECK_SIGN_ID:-}"
if [[ -z "$SIGN_ID" ]]; then
    SIGN_ID="$(security find-identity -v -p codesigning | grep "Apple Development" | head -1 | awk '{print $2}' || true)"
fi

swift build -c release
BIN="$(swift build -c release --show-bin-path)/VolumeDeck"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/VolumeDeck"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

# Bundle ID: VOLUMEDECK_BUNDLE_ID, if set, replaces the value in Info.plist (before signing).
if [[ -n "${VOLUMEDECK_BUNDLE_ID:-}" ]]; then
    plutil -replace CFBundleIdentifier -string "$VOLUMEDECK_BUNDLE_ID" "$APP/Contents/Info.plist"
fi

if [[ -n "$SIGN_ID" ]]; then
    codesign --force --sign "$SIGN_ID" "$APP"
else
    echo "Warning: no 'Apple Development' signing identity found; using an ad-hoc signature (permissions may reset on every build). Set VOLUMEDECK_SIGN_ID to choose one." >&2
    codesign --force --sign - "$APP"
fi

if [[ "${1:-}" == "--install" ]]; then
    pkill -x VolumeDeck || true
    mkdir -p "$HOME/Applications"
    ditto "$APP" "$HOME/Applications/VolumeDeck.app"
    open "$HOME/Applications/VolumeDeck.app"
    echo "Installed: $HOME/Applications/VolumeDeck.app"
else
    echo "$PWD/$APP"
fi
