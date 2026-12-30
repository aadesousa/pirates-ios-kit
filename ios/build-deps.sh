#!/bin/bash
# On the Mac: SDL3 and the Bink part of FFmpeg as static libraries for arm64 iOS, in build/ios-deps. The sources (pinned,
# checked) are in build/ios-prep/src, from ios/prepare.sh on Linux. A library that is already there is left alone.
# SIM=1: the same for the iOS Simulator on an Intel Mac, in build/ios-sim-deps (ios/sim.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD src=$PWD/build/ios-prep/src jobs=${J:-4}
name=ios sdkname=iphoneos arch=arm64 platform=2 suffix="" more=""   # platform 2 is iOS, 7 its simulator
[ -z "${SIM:-}" ] || name=ios-sim sdkname=iphonesimulator arch=x86_64 platform=7 suffix=-simulator more=--disable-x86asm
out=$PWD/build/$name-deps
min=${IPHONEOS_DEPLOYMENT_TARGET:-17.0}
sdk=$(xcrun --sdk $sdkname --show-sdk-path)
[ -f "$src/SDL/done" ] && [ -f "$src/ffmpeg/done" ] || { echo "no sources in $src: run ios/prepare.sh on Linux and copy build/ios-prep"; exit 1; }
work=$root/build/$name-deps-work; mkdir -p "$work" "$out"
if [ ! -f "$out/SDL3/done" ]; then
    # No HIDAPI: on iOS that is only the Steam Controller over Bluetooth, which needs a permission in Info.plist.
    rm -rf "$out/SDL3" "$work/SDL"
    sdl=$src/SDL
    if [ -n "${SIM:-}" ]; then  # the test scripts' gamepad is SDL's virtual one, which SDL leaves out along with HIDAPI
        sdl=$work/SDL-src; rm -rf "$sdl"; cp -R "$src/SDL" "$sdl"
        sed -i '' 's/^dep_option(SDL_VIRTUAL_JOYSTICK .*/set(SDL_VIRTUAL_JOYSTICK ON)/' "$sdl/CMakeLists.txt"
    fi
    cmake -S "$sdl" -B "$work/SDL" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$out/SDL3" \
        -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=$sdkname -DCMAKE_OSX_ARCHITECTURES=$arch -DCMAKE_OSX_DEPLOYMENT_TARGET="$min" \
        -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST_LIBRARY=OFF -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF \
        -DSDL_HIDAPI=OFF > "$work/SDL.log" 2>&1 \
        || { tail -30 "$work/SDL.log"; exit 1; }
    nice -n 5 cmake --build "$work/SDL" -j "$jobs" >> "$work/SDL.log" 2>&1 || { grep -A5 "error:" "$work/SDL.log" | head -40; exit 1; }
    cmake --install "$work/SDL" >> "$work/SDL.log" 2>&1
    [ -f "$out/SDL3/lib/libSDL3.a" ]; touch "$out/SDL3/done"
fi
if [ ! -f "$out/ffmpeg/done" ]; then
    rm -rf "$out/ffmpeg" "$work/ffmpeg"; cp -R "$src/ffmpeg" "$work/ffmpeg"
    target="-target $arch-apple-ios$min$suffix"
    ( cd "$work/ffmpeg" &&
      # The configure line of linux/docker/Dockerfile (Bink only, LGPL), cross-compiled.
      ./configure --prefix="$out/ffmpeg" --enable-cross-compile --target-os=darwin --arch=$arch $more \
        --cc="$(xcrun --sdk $sdkname --find clang)" --sysroot="$sdk" --extra-cflags="$target" --extra-ldflags="$target" \
        --disable-everything --disable-programs --disable-doc --disable-debug --disable-network --disable-autodetect --enable-pic \
        --enable-static --disable-shared --enable-decoder=bink,binkaudio_rdft,binkaudio_dct --enable-demuxer=bink \
        --enable-protocol=file --enable-swscale --enable-swresample --disable-avdevice --disable-avfilter &&
      nice -n 5 make -j"$jobs" install ) > "$work/ffmpeg.log" 2>&1 || { tail -30 "$work/ffmpeg.log"; tail -20 "$work/ffmpeg/ffbuild/config.log"; exit 1; }
    [ -f "$out/ffmpeg/lib/libavformat.a" ]; touch "$out/ffmpeg/done"
fi
for lib in "$out"/SDL3/lib/libSDL3.a "$out"/ffmpeg/lib/*.a; do
    lipo -archs "$lib" | grep -qx $arch || { echo "$lib is not $arch"; exit 1; }
    otool -l "$lib" | awk '/platform/{print $2}' | sort -u | grep -qx $platform || { echo "$lib is not for $sdkname"; exit 1; }
done
echo "libraries ready: $out"
