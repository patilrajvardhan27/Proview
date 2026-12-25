#!/usr/bin/env bash
# Builds ProView.app: compiles in release mode, assembles the bundle,
# and signs it with the hardened runtime and App Sandbox entitlements.
#
# Usage: scripts/build-app.sh [signing identity]
#   Without an identity the app is signed ad hoc (runs on this Mac only).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IDENTITY="${1:--}"
APP="$ROOT/build/ProView.app"

cd "$ROOT"
swift build -c release --product ProView
BIN="$(swift build -c release --show-bin-path)/ProView"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ProView"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
# The icon is built from Resources/AppIcon-source.png by scripts/make-icon.swift; run it again after changing the artwork.
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
# The practice document (Help ▸ Open Practice Document), built by scripts/make-guide.swift.
cp "$ROOT/Resources/Getting Started.pdf" "$APP/Contents/Resources/Getting Started.pdf"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

# Notarization requires a secure timestamp; ad hoc signatures cannot carry one.
if [ "$IDENTITY" = "-" ]; then TIMESTAMP="--timestamp=none"; else TIMESTAMP="--timestamp"; fi
codesign --force --options runtime "$TIMESTAMP" \
  --entitlements "$ROOT/Resources/ProView.entitlements" \
  --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=1 "$APP"

echo "Built: $APP"
if [ "$IDENTITY" = "-" ]; then
  echo "Note: ad hoc signed. Other Macs will refuse to open it; sign with a Developer ID and notarize to distribute."
fi
