#!/bin/bash
# On the Mac: the unsigned IPA, out/Pirates.ipa, checked. Needs what ios/prepare.sh made on Linux (it says so if not).
#   ios/build.sh           J=4: jobs. The first run also builds SDL3 and FFmpeg.
#   ios/build.sh code      compiles and links only, going on after errors: every error in one run
set -euo pipefail
cd "$(dirname "$0")/.."
jobs=${J:-4}
for need in cmake ninja xcrun; do command -v $need > /dev/null || { echo "$need is missing (Xcode; brew install cmake ninja)"; exit 1; }; done
rm -rf out/Payload out/Pirates.ipa    # a failed build leaves no older one behind
for need in build/gamebryo/src/CoreLibs build/macos-deps/wine/include/wine/windows build/ios-prep/vkd3d/done build/ios-prep/asmshader/done; do
    [ -e "$need" ] || { echo "$need is missing: run ios/prepare.sh on Linux, then copy build/ along"; exit 1; }
done
xcrun -sdk iphoneos metal --version > /dev/null 2>&1 || { echo "Xcode's Metal toolchain is missing: xcodebuild -downloadComponent MetalToolchain"; exit 1; }
J=$jobs ios/build-deps.sh
launcher=(); command -v ccache > /dev/null && launcher=(-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache -DCMAKE_OBJCXX_COMPILER_LAUNCHER=ccache)
cmake -S ios -B build/ios -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 ${launcher[@]+"${launcher[@]}"}
if [ "${1:-}" = code ]; then
    nice -n 5 ninja -C build/ios -j "$jobs" -k 0 pirates64 shaders
    exit
fi
nice -n 5 ninja -C build/ios -j "$jobs" pirates64 shaders

app=out/Payload/Pirates.app; mkdir -p "$app/licenses"
cp build/ios/Pirates "$app/Pirates"
cp build/ios/d3d9metal.metallib dist/KeyMap_WASD.ini "$app/"
cp -R dist/pirates64_assets "$app/"
cp ios/icons/*.png "$app/"
cp build/ios-prep/src/SDL/LICENSE.txt "$app/licenses/SDL3.txt"
cp linux/d3dx/wine/COPYING.LIB "$app/licenses/LGPL-2.1.txt"
cp macos/d3d9metal/LICENSES.md "$app/licenses/d3d9metal.md"
cp macos/package/licenses/EMBEDDED-SOURCES.txt "$app/licenses/"
cp linux/miles/third_party/sadie2_d1/LICENSE.txt "$app/licenses/SADIE-II.txt"
cp ios/Info.plist "$app/Info.plist"
commit=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
plutil -replace CFBundleVersion -string "$(date +%Y%m%d.%H%M)" "$app/Info.plist"
plutil -insert PiratesCommit -string "$commit" "$app/Info.plist"
plutil -convert binary1 "$app/Info.plist"
printf 'APPL????' > "$app/PkgInfo"
xcrun strip -x "$app/Pirates"              # function names stay in, for the crash lines in the log
codesign --remove-signature "$app/Pirates" 2>/dev/null || true
(cd out && zip -qry -9 Pirates.ipa Payload)
ios/check-ipa.sh out/Pirates.ipa
sync
shasum -a 256 out/Pirates.ipa
