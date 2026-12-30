#!/bin/bash
# On an Intel Mac, for tests only (nothing of it goes to the phone): the app and the renderer's own checks for the iOS
# Simulator, x86_64, in out-sim/. The same sources and settings as ios/build.sh except the processor and the SDK.
#   ios/sim.sh             J=4: jobs
set -euo pipefail
cd "$(dirname "$0")/.."
jobs=${J:-4}
J=$jobs SIM=1 ios/build-deps.sh
launcher=(); command -v ccache > /dev/null && launcher=(-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache -DCMAKE_OBJCXX_COMPILER_LAUNCHER=ccache)
cmake -S ios -B build/ios-sim -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphonesimulator \
    -DCMAKE_OSX_ARCHITECTURES=x86_64 -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 -DPIRATES_IOS_DEPS="$PWD/build/ios-sim-deps" ${launcher[@]+"${launcher[@]}"}
nice -n 5 ninja -C build/ios-sim -j "$jobs" -k 0 pirates64 shaders checks
rm -rf out-sim; mkdir -p out-sim
bundle() {  # executable, app name, bundle ID
    local app=out-sim/$2.app; mkdir -p "$app"
    cp "build/ios-sim/$1" "$app/$2"
    cp build/ios-sim/d3d9metal.metallib dist/KeyMap_WASD.ini ios/icons/*.png "$app/"
    cp -R dist/pirates64_assets "$app/"
    cp ios/Info.plist "$app/Info.plist"
    plutil -replace CFBundleSupportedPlatforms -json '["iPhoneSimulator"]' "$app/Info.plist"
    plutil -remove UIRequiredDeviceCapabilities "$app/Info.plist"
    plutil -replace CFBundleExecutable -string "$2" "$app/Info.plist"
    plutil -replace CFBundleIdentifier -string "$3" "$app/Info.plist"
    plutil -insert PiratesCommit -string "$(git rev-parse --short HEAD 2>/dev/null || echo unknown)-sim" "$app/Info.plist"
    codesign -f -s - "$app"
}
bundle Pirates Pirates io.github.aadesousa.pirates
for check in statecheck stencilcheck msaacheck ffkeycheck sm1check; do bundle $check $check io.github.aadesousa.pirates.$check; done
echo "simulator apps: OK"
