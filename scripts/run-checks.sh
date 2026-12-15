#!/usr/bin/env bash
# Runs the core logic checks and the app-layer integration checks.
# Works with Command Line Tools alone (no Xcode / XCTest required).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/.build/checks"
mkdir -p "$OUT/fixtures"
cd "$ROOT"

echo "== Core logic checks"
swift run --quiet ReaderChecks

echo "== Building fixtures"
swiftc -O Checks/Integration/MakeFixtures.swift -o "$OUT/make-fixtures"
"$OUT/make-fixtures" "$OUT/fixtures" >/dev/null

echo "== Integration checks"
swiftc -parse-as-library -emit-module -emit-library -static -module-name ReaderCore \
  -emit-module-path "$OUT/ReaderCore.swiftmodule" -o "$OUT/libReaderCore.a" Sources/ReaderCore/*.swift
mkdir -p "$OUT/integration"
cp Checks/Integration/IntegrationMain.swift "$OUT/integration/main.swift"
find Sources/ProView -name '*.swift' ! -name main.swift -print0 |
  xargs -0 swiftc -swift-version 6 -default-isolation MainActor -I "$OUT" -L "$OUT" -lReaderCore \
    "$OUT/integration/main.swift" -o "$OUT/integration-checks"
"$OUT/integration-checks" "$OUT/fixtures"
