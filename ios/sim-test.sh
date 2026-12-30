#!/bin/bash
# On the Mac, after ios/sim.sh: runs the renderer's checks in the iOS Simulator, without a window. Each must end with 0.
# The Simulator's Metal goes to this Mac's own graphics driver: a pass says that the calls are right and that the generated
# shaders give the right numbers there; it says nothing about the phone's chip, its speed or its memory.
#   ios/sim-test.sh "iPhone 17 Pro Max"
set -uo pipefail
cd "$(dirname "$0")/.."
name=${1:-iPhone 17 Pro Max}; logs=$PWD/out-sim/logs; mkdir -p "$logs"
dev=$(xcrun simctl list devices available | grep -F "$name (" | head -1 | grep -oE '[0-9A-F-]{36}')
[ -n "$dev" ] || { echo "no simulator called $name"; exit 1; }
xcrun simctl bootstatus "$dev" -b > "$logs/boot.log" 2>&1 || { tail -5 "$logs/boot.log"; exit 1; }
bad=0
run() {  # log name, check, then VAR=value settings and arguments
    local log=$logs/$1.log check=$2 pid code; shift 2
    local settings=() arguments=()
    for word; do case $word in *=*) [ "${word#--}" = "$word" ] && settings+=("SIMCTL_CHILD_$word") || arguments+=("$word");; *) arguments+=("$word");; esac; done
    env ${settings[@]+"${settings[@]}"} xcrun simctl launch --console --terminate-running-process "$dev" \
        "io.github.aadesousa.pirates.$check" ${arguments[@]+"${arguments[@]}"} > "$log" 2>&1 & pid=$!
    for i in $(seq 180); do kill -0 $pid 2>/dev/null || break; sleep 1; done
    kill -0 $pid 2>/dev/null && { kill $pid; xcrun simctl terminate "$dev" "io.github.aadesousa.pirates.$check" 2>/dev/null; echo "still running after 180 s" >> "$log"; }
    wait $pid 2>/dev/null
    code=$(sed -n 's/^CHECK .* ended with \([0-9]*\).*/\1/p' "$log")
    [ "$code" = 0 ] || bad=1
    echo "$(basename "$log" .log): ended with ${code:-nothing (crashed or hung)}, $(grep -oE '[0-9]+ checks, [0-9]+ failures' "$log" | tail -1)"
}
for check in ffkeycheck sm1check statecheck stencilcheck msaacheck; do
    xcrun simctl install "$dev" "out-sim/$check.app" || exit 1
    run $check $check
done
run msaacheck-hard msaacheck PIRATES_D3D9METAL_A2C=0 --hard
run msaacheck-ssaa2 msaacheck PIRATES_D3D9METAL_SSAA=1 --ssaa=2
run msaacheck-ssaa4 msaacheck PIRATES_D3D9METAL_SSAA=1 --ssaa=4
[ $bad = 0 ] && echo "simulator checks: OK" || { echo "simulator checks: FAILED (logs in $logs)"; exit 1; }
