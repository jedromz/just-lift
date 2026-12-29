#!/usr/bin/env bash
# Fast gate of the ios-swift stack (factory-gate-v1 contract): exit 0 = pass,
# last stdout line = JSON summary.
#   1. swift test in Packages/JustLiftKit (macOS host; Swift Testing + XCTest)
#   2. xcodebuild build of the JustLift app for the iOS Simulator
# Simulator test execution is not part of the gate: with Xcode 16.1 on this
# macOS it fails to connect to the simulator test services (see delivery #4).
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
JQ=/usr/bin/jq; [ -x "$JQ" ] || JQ=jq
PKG=Packages/JustLiftKit
logs="$(mktemp -d "${TMPDIR:-/tmp}/gate-fast.XXXXXX")"
ok=true passed=0 failed=0 warnings=0

if [ -f "$PKG/Package.swift" ]; then
  (cd "$PKG" && swift test) > "$logs/test.txt" 2>&1 || ok=false
  passed=$(grep -E '^. Test .+ passed after' "$logs/test.txt" | grep -vc 'Test run with' || true)
  failed=$(grep -E '^. Test .+ failed after' "$logs/test.txt" | grep -vc 'Test run with' || true)
  xp=$(sed -nE 's/.*Executed ([0-9]+) tests?, with ([0-9]+) failures?.*/\1 \2/p' "$logs/test.txt" | tail -n1)
  if [ -n "$xp" ]; then set -- $xp; passed=$((passed + $1 - $2)); failed=$((failed + $2)); fi
  if [ "$ok" != true ]; then
    echo "FAIL swift test:"; grep -E 'error:|✘|failed' "$logs/test.txt" | head -n 30
  fi
  [ "$passed" -gt 0 ] || { ok=false; echo "FAIL no tests ran"; }
else
  ok=false; echo "FAIL missing $PKG/Package.swift"
fi

if [ -d JustLift.xcodeproj ]; then
  if ! xcodebuild -project JustLift.xcodeproj -scheme JustLift -destination 'generic/platform=iOS Simulator' \
       -derivedDataPath .build/xcode ARCHS=arm64 CODE_SIGNING_ALLOWED=NO -quiet build > "$logs/build.txt" 2>&1; then
    ok=false; echo "FAIL xcodebuild build:"; grep -E 'error:' "$logs/build.txt" | head -n 30
  fi
  warnings=$(grep -cE '^/.*: warning:' "$logs/build.txt" || true)
else
  ok=false; echo "FAIL missing JustLift.xcodeproj"
fi

rm -rf "$logs"
"$JQ" -nc --argjson p "$ok" --argjson tp "$passed" --argjson tf "$failed" --argjson w "$warnings" \
  '{gate:"fast", stack:"ios-swift", passed:$p, tests:{passed:$tp, failed:$tf}, warnings:$w}'
[ "$ok" = true ]
