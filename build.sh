#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${BUILD_DIR:-$PWD/.build}"
swift test --scratch-path "$build"
swift build --scratch-path "$build" -c release
bin=$(swift build --scratch-path "$build" -c release --show-bin-path)
app="$PWD/WindowCycle.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
install -m 755 "$bin/WindowCycle" "$app/Contents/MacOS/WindowCycle"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
