#!/usr/bin/env bash
# Builds ProView from source on this Mac and installs it in Applications.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/patilrajvardhan27/Proview/main/scripts/install.sh)
#   or, from a clone:  scripts/install.sh
#
# A build made on your own Mac carries no "downloaded from the internet" flag, so macOS opens
# it without the "could not verify" warning that unsigned downloads get. Needs macOS 14 or
# later and the Xcode Command Line Tools (Swift 6.2 or later). Run it again to update.
#
# Environment: PROVIEW_REPO (git URL), PROVIEW_SRC (where the source is kept),
#              PROVIEW_DEST (install folder; default /Applications, else ~/Applications),
#              PROVIEW_NO_OPEN=1 (don't open the app afterwards).
set -euo pipefail

REPO="${PROVIEW_REPO:-https://github.com/patilrajvardhan27/Proview.git}"
SRC="${PROVIEW_SRC:-$HOME/.proview/src}"

say() { printf '\033[1m==> %s\033[0m\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# --- Requirements
[ "$(uname -s)" = "Darwin" ] || fail "ProView is a Mac app; run this on macOS."
major="$(sw_vers -productVersion | cut -d. -f1)"
[ "$major" -ge 14 ] || fail "ProView needs macOS 14 or later (this Mac has $(sw_vers -productVersion))."
if ! xcode-select -p >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1; then
  say "Installing the Xcode Command Line Tools (a macOS window will open)"
  xcode-select --install 2>/dev/null || true
  fail "Finish installing the Command Line Tools, then run this again."
fi
swift_version="$(swift --version 2>/dev/null | sed -nE 's/.*Swift version ([0-9]+)\.([0-9]+).*/\1 \2/p' | head -1)"
read -r swift_major swift_minor <<<"${swift_version:-0 0}"
if [ "$swift_major" -lt 6 ] || { [ "$swift_major" -eq 6 ] && [ "$swift_minor" -lt 2 ]; }; then
  fail "ProView needs Swift 6.2 or later (found ${swift_major}.${swift_minor}). Update the Command Line Tools in System Settings ▸ General ▸ Software Update."
fi
command -v git >/dev/null 2>&1 || fail "git is missing; it comes with the Command Line Tools."

# --- Source: this clone when run from one, otherwise a kept copy that is updated each run
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
if [ -n "$here" ] && [ -f "$here/../Package.swift" ] && [ -f "$here/build-app.sh" ]; then
  ROOT="$(cd "$here/.." && pwd)"
  say "Building from $ROOT"
else
  if [ -d "$SRC/.git" ]; then
    say "Updating the source in $SRC"
    git -C "$SRC" pull --ff-only --quiet
  else
    say "Downloading the source to $SRC"
    mkdir -p "$(dirname "$SRC")"
    git clone --depth 1 --quiet "$REPO" "$SRC"
  fi
  ROOT="$SRC"
fi

# --- Build (signed for this Mac only)
say "Building ProView (this takes a minute or two)"
"$ROOT/scripts/build-app.sh" >/dev/null
APP="$ROOT/build/ProView.app"
[ -d "$APP" ] || fail "The build didn't produce ProView.app."

# --- Install
DEST="${PROVIEW_DEST:-/Applications}"
if [ ! -w "$DEST" ]; then
  DEST="$HOME/Applications"
  mkdir -p "$DEST"
fi
if pgrep -x ProView >/dev/null 2>&1; then
  say "Quitting the running ProView"
  osascript -e 'quit app "ProView"' >/dev/null 2>&1 || true
  sleep 1
fi
say "Installing to $DEST/ProView.app"
rm -rf "$DEST/ProView.app"
ditto "$APP" "$DEST/ProView.app"
# A copy made here isn't quarantined; clear the flag anyway in case an older download left one.
xattr -dr com.apple.quarantine "$DEST/ProView.app" 2>/dev/null || true

if [ -n "${PROVIEW_NO_OPEN:-}" ]; then
  say "Done: $DEST/ProView.app"
else
  say "Done. Opening ProView."
  open "$DEST/ProView.app"
fi
