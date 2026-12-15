#!/usr/bin/env bash
# Builds the downloadable installer: a disk image with ProView and a shortcut to
# Applications, so people drag the app across to install it.
#
# Usage:
#   scripts/make-dmg.sh                                   # test build, this Mac only
#   scripts/make-dmg.sh "Developer ID Application: …" <notary-profile>
#
# With an identity and a notarytool keychain profile, the app and the disk image are
# signed, notarized and stapled, so they open on any Mac without a Gatekeeper warning.
# Create the profile once with:
#   xcrun notarytool store-credentials <notary-profile> --apple-id <email> --team-id <TEAMID>
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IDENTITY="${1:-}"
PROFILE="${2:-}"
if [ -n "$IDENTITY" ] && [ -z "$PROFILE" ]; then
  echo "A notary profile is needed with a signing identity (see the usage at the top of this script)." >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
APP="$ROOT/build/ProView.app"
DMG="$ROOT/build/ProView-$VERSION.dmg"
STAGING="$ROOT/build/dmg-staging"

"$ROOT/scripts/build-app.sh" ${IDENTITY:+"$IDENTITY"}

if [ -n "$IDENTITY" ]; then
  echo "== Notarizing the app"
  ZIP="$ROOT/build/ProView-notarize.zip"
  ditto -c -k --keepParent "$APP" "$ZIP"
  xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
  rm -f "$ZIP"
  xcrun stapler staple "$APP"
fi

echo "== Building the disk image"
rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/ProView.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "ProView $VERSION" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGING"

if [ -n "$IDENTITY" ]; then
  echo "== Signing and notarizing the disk image"
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"
  xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose "$DMG"
else
  echo "Note: not signed or notarized. Other Macs will block this disk image; use it for testing only."
fi

shasum -a 256 "$DMG"
echo "Installer: $DMG"
