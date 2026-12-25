#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
bundle="$dir/Fixture.app/Contents"
mkdir -p "$bundle/MacOS"
sed 's/WindowCycle/Fixture/g;s/windowcycle.app/windowcycle.fixture/;s/<key>LSUIElement<\/key><true\/>//' Info.plist > "$bundle/Info.plist"
swiftc -parse-as-library scripts/Fixture.swift -o "$bundle/MacOS/Fixture"
codesign --force -s - "$dir/Fixture.app"
swiftc Sources/WindowCycle/{Windows,OtherSpaces}.swift scripts/Probe.swift -o "$dir/Probe"
"$bundle/MacOS/Fixture" > "$dir/state" &
pid=$!
sleep 1.2
result=0
"$dir/Probe" "$pid" "$@" || result=$?
wait "$pid"
uniq "$dir/state"
if ! awk '
    /:false:true:false .*:true:true:true/ {if (stage == 0) stage=1; if (stage == 2) stage=3}
    /:true:true:true .*:false:true:false/ {if (stage == 1) stage=2}
    END {exit (stage != 3)}
' "$dir/state"; then exit 6; fi
exit "$result"
