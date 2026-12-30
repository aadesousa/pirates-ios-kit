#!/bin/bash
# On the Mac: looks an IPA over before it goes to the phone. Any wrong thing fails.
#   ios/check-ipa.sh out/Pirates.ipa
set -euo pipefail
ipa=$1; work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
bad=0; wrong() { echo "WRONG: $*"; bad=1; }
unzip -tq "$ipa" && unzip -q "$ipa" -d "$work"
app=$work/Payload/Pirates.app; exe=$app/Pirates; plist=$app/Info.plist
[ "$(ls "$work/Payload")" = Pirates.app ] || wrong "Payload holds something else"
value() { plutil -extract "$1" raw "$plist" 2>/dev/null || echo "(none)"; }
is() { [ "$(value "$1")" = "$2" ] || wrong "Info.plist $1 is $(value "$1"), not $2"; }
is CFBundleIdentifier io.github.aadesousa.pirates
is CFBundleExecutable Pirates
is CFBundleDisplayName Pirates
is MinimumOSVersion 17.0
is UIFileSharingEnabled true
is LSSupportsOpeningDocumentsInPlace true
is UIRequiresFullScreen true
is UISupportedInterfaceOrientations.0 UIInterfaceOrientationLandscapeLeft
is UISupportedInterfaceOrientations.1 UIInterfaceOrientationLandscapeRight
[ "$(lipo -archs "$exe")" = arm64 ] || wrong "architectures: $(lipo -archs "$exe")"
build=$(xcrun vtool -show-build "$exe")
echo "$build" | grep -q "platform IOS$" || wrong "not an iOS executable"
echo "$build" | grep -q "minos 17.0" || wrong "minimum iOS: $(echo "$build" | grep minos)"
otool -hv "$exe" | grep -q PIE || wrong "not position independent"
others=$(otool -L "$exe" | tail -n +2 | awk '{print $1}' | grep -vE '^(/System/Library/Frameworks/|/usr/lib/)' || true)
[ -z "$others" ] || wrong "links libraries that are not the system's: $others"
otool -l "$exe" | awk '/LC_MAIN/{m=1} m&&/stacksize/{print $2; m=0}' | grep -qx 8388608 || wrong "the main thread's stack is not 8 MB"
# Calls that iOS does not have or does not allow.
xcrun nm -u "$exe" | grep -E '^_(system|fork|vfork|popen|posix_spawnp?|execv|execvp|execl)$' && wrong "calls programs (above)" || true
for f in d3d9metal.metallib KeyMap_WASD.ini pirates64_assets/fonts pirates64_assets/pad PkgInfo AppIcon60x60@2x.png AppIcon60x60@3x.png; do
    [ -s "$app/$f" ] || wrong "$f is missing"
done
[ "$(head -c 4 "$app/d3d9metal.metallib")" = MTLB ] || wrong "d3d9metal.metallib is not a Metal library"
# None of the game's own files, and no dynamic code beside the executable.
found=$(find "$app" -iname '*.fpk' -o -iname '*.bik' -o -iname '*.nif' -o -iname '*.exe' -o -iname '*.dll' -o -iname '*.dylib' -o -iname '*.pirates_savegame' -o -iname 'Assets')
[ -z "$found" ] || wrong "does not belong in it: $found"
size=$(stat -f %z "$ipa"); [ "$size" -lt 200000000 ] || wrong "larger than expected: $size bytes"
[ $bad = 0 ] && echo "ipa check: OK ($((size / 1048576)) MB)" || { echo "ipa check: FAILED"; exit 1; }
