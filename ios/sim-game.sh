#!/bin/bash
# On the Mac, after ios/sim.sh: the game in the iOS Simulator, driven by a script (src/platform/HeadlessScript.h) and without
# a window. It needs your own Assets (and custom) in the app's Documents there: xcrun simctl get_app_container DEVICE io.github.aadesousa.pirates data
#   ios/sim-game.sh TAG SCRIPT [game arguments]     pictures: out-sim/game/TAG_*.png, logs: out-sim/game/TAG.log, TAG-graphics.log
# HOME_AT="45 60": seconds after the start at which the app is left and, 6 s later, opened again.   T=300: time limit
set -uo pipefail
tag=$1 script=$(cd "$(dirname "$2")" && pwd)/$(basename "$2"); shift 2
cd "$(dirname "$0")/.."
name=${SIM:-iPhone 17 Pro Max} id=io.github.aadesousa.pirates out=$PWD/out-sim/game; mkdir -p "$out"
dev=$(xcrun simctl list devices available | grep -F "$name (" | head -1 | grep -oE '[0-9A-F-]{36}')
osascript -e "set volume output muted true"      # a build machine: no sound
xcrun simctl bootstatus "$dev" -b > "$out/boot.log" 2>&1
xcrun simctl terminate "$dev" $id 2> /dev/null
xcrun simctl install "$dev" out-sim/Pirates.app || exit 1
docs=$(xcrun simctl get_app_container "$dev" $id data)/Documents; mkdir -p "$docs/shots"
rm -f "$docs/shots/${tag}_"* "$out/${tag}_"* "$out/$tag"*.log
sed "s#@T@#$tag#g; s#build/det/#shots/#g" "$script" > "$docs/$tag.script"
xcrun simctl launch "$dev" $id /headlesstest "/script=$docs/$tag.script" "$@" > /dev/null; began=$(date +%s)
running() { [ "$(xcrun simctl spawn "$dev" launchctl list 2> /dev/null | grep -c "$id")" -gt 0 ]; }
sleep 3
for at in ${HOME_AT:-}; do
    while [ $(($(date +%s) - began)) -lt "$at" ]; do sleep 0.5; done
    xcrun simctl launch "$dev" com.apple.Preferences > /dev/null; sleep 4
    xcrun simctl io "$dev" screenshot "$out/${tag}_left_$at.png" > /dev/null 2>&1; sleep 2
    xcrun simctl launch "$dev" $id > /dev/null
done
while running && [ $(($(date +%s) - began)) -lt "${T:-300}" ]; do sleep 2; done
running && { echo "still running after ${T:-300} s: ended"; xcrun simctl terminate "$dev" $id; }
cp "$docs/log.txt" "$out/$tag.log"; cp "$docs/graphics.log" "$out/$tag-graphics.log" 2> /dev/null
for f in "$docs/shots/${tag}_"*.bmp; do [ -f "$f" ] && sips -s format png "$f" --out "$out/$(basename "${f%.bmp}").png" > /dev/null && rm "$f"; done
echo "$tag: $(grep -o 'the game ended with .*' "$out/$tag.log" || echo 'no clean end'), $(ls "$out/${tag}_"*.png 2> /dev/null | grep -vc _left_) of $(grep -c '^[^#]* shot ' "$docs/$tag.script") pictures"
