#!/bin/bash
# On Linux: compiles the iPhone build's C and C++ for arm64 iOS with its own CMake project, so that a Mac run is not
# spent on ordinary compile errors, then links the objects as a trial (duplicate symbols, interface IDs nobody
# defines); what only the Mac has (the .mm files, SDL, FFmpeg, vkd3d's joined object) stays undefined. Darwin's headers are the open-source ones that Zig
# carries. Apple's Objective-C frameworks are not among them: the .mm files are left to the Mac.
# Then the start screen's own logic is tested as a Linux program.
#   ios/check.sh ZIG_LIB_DIR         after ios/prepare.sh; J=3: jobs
# ZIG_LIB_DIR: the folder lib of Zig 0.17.1 for any computer, unpacked (ziglang.org/download).
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
if [ -z "${IN_BOX:-}" ]; then
    zig=$(cd "${1:-/nowhere}" 2>/dev/null && pwd) && [ -d "$zig/libc/include/any-darwin-any" ] ||
        { echo "usage: ios/check.sh ZIG_LIB_DIR   (the folder lib of an unpacked Zig 0.17.1, which has Darwin's headers)"; exit 1; }
    [ -f build/ios-prep/src/ffmpeg/done ] || { echo "run ios/prepare.sh first"; exit 1; }
    exec nice -n 15 docker run --rm --init -u "$(id -u):$(id -g)" -e IN_BOX=1 -e J="${J:-3}" -e HOME=/tmp -v "$root:$root" -v "$zig:/zig:ro" \
        --cpus "${J:-3}" --memory 5g pirates64-linux-build bash "$root/ios/check.sh"
fi
b=$root/build/ios-check; sdk=$b/iPhoneOS.sdk; mkdir -p "$b"
clang++ -std=c++20 -Wall -Wextra -fsanitize=address,undefined -g ios/tests/setup_test.cpp -o "$b/setup_test" && "$b/setup_test"
if [ ! -f "$sdk/done" ]; then
    rm -rf "$sdk"; mkdir -p "$sdk/usr/include/c++/v1" "$sdk/usr/lib" "$sdk/System/Library/Frameworks"
    cp -r /zig/libc/include/any-darwin-any/. "$sdk/usr/include/"
    cp -r /zig/libcxx/include/. /zig/libcxxabi/include/. "$sdk/usr/include/c++/v1/"
    cat > "$sdk/usr/include/c++/v1/__config_site" <<'H'
#pragma once
#define _LIBCPP_ABI_VERSION 1
#define _LIBCPP_ABI_NAMESPACE __1
#define _LIBCPP_HAS_THREADS 1
#define _LIBCPP_HAS_MONOTONIC_CLOCK 1
#define _LIBCPP_HAS_TERMINAL 1
#define _LIBCPP_HAS_MUSL_LIBC 0
#define _LIBCPP_HAS_THREAD_API_PTHREAD 1
#define _LIBCPP_HAS_THREAD_API_EXTERNAL 0
#define _LIBCPP_HAS_THREAD_API_WIN32 0
#define _LIBCPP_HAS_VENDOR_AVAILABILITY_ANNOTATIONS 0
#define _LIBCPP_HAS_FILESYSTEM 1
#define _LIBCPP_HAS_RANDOM_DEVICE 1
#define _LIBCPP_HAS_LOCALIZATION 1
#define _LIBCPP_HAS_UNICODE 1
#define _LIBCPP_HAS_WIDE_CHARACTERS 1
#define _LIBCPP_HAS_TIME_ZONE_DATABASE 0
#define _LIBCPP_INSTRUMENTATION_WITH_ASAN 0
#define _LIBCPP_PSTL_BACKEND_SERIAL
#define _LIBCPP_HARDENING_MODE_DEFAULT 2
#define _LIBCPP_ASSERTION_SEMANTIC_DEFAULT 2
#define _LIBCPP_LIBC_PICOLIBC 0
#define _LIBCPP_LIBC_NEWLIB 0
H
    touch "$sdk/done"
fi
# The libraries' headers without the libraries.
deps=$b/deps; prep=$root/build/ios-prep
mkdir -p "$deps/SDL3/include" "$deps/ffmpeg/include"
cp -r "$prep/src/SDL/include/SDL3" "$deps/SDL3/include/"
cp -r /opt/deps/include/libav* /opt/deps/include/libsw* "$deps/ffmpeg/include/"
# The joining of vkd3d's objects needs Apple's linker: a stand-in that only makes the file.
mkdir -p "$b/bin"
printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -o ] && : > "$2"; shift; done\n' > "$b/bin/xcrun"; chmod +x "$b/bin/xcrun"
export PATH=$b/bin:$PATH
flags="-target arm64-apple-ios17.0"
[ -f "$b/build.ninja" ] || cmake -S ios -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$sdk" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 \
    -DCMAKE_C_COMPILER=/usr/bin/clang-20 -DCMAKE_CXX_COMPILER=/usr/bin/clang++-20 -DCMAKE_OBJCXX_COMPILER=/usr/bin/clang++-20 \
    -DCMAKE_C_COMPILER_WORKS=1 -DCMAKE_CXX_COMPILER_WORKS=1 -DCMAKE_OBJCXX_COMPILER_WORKS=1 \
    -DCMAKE_AR=/usr/bin/llvm-ar-20 -DCMAKE_RANLIB=/usr/bin/llvm-ranlib-20 -DCMAKE_INSTALL_NAME_TOOL=/usr/bin/llvm-install-name-tool-20 \
    -DCMAKE_C_FLAGS="$flags" -DCMAKE_CXX_FLAGS="$flags -include $sdk/usr/include/c++/v1/__config_site" -DCMAKE_OBJCXX_FLAGS="$flags" \
    -DPIRATES_IOS_DEPS="$deps" -DPIRATES_EXTRA_INCLUDE="$root/build/casefix"
ninja -C "$b" -k 0 -j"${J:-3}" $(ninja -C "$b" -t targets all | grep -oE '^[^:]*\.o:' | tr -d : | grep -vE '\.mm\.o$|_test\.dir|vkd3d_shader\.o$')
echo "ios/check.sh: all of it compiles"
# All objects at once, archive members the real link might leave out included: stricter than Apple's linker.
mapfile -t objects < <(ninja -C "$b" -t targets all | grep -oE '^[^:]*\.o:' | tr -d : | grep -vE '\.mm\.o$|_test\.dir|vkd3d_shader\.o$|^vkd3d/')
cd "$b"
ld64.lld-20 -arch arm64 -platform_version ios 17.0 17.0 -undefined dynamic_lookup --error-limit=0 -o link-trial "${objects[@]}" \
    > link-trial.log 2>&1 || { grep -A2 'error' link-trial.log | head -40; echo "ios/check.sh: the trial link FAILED ($(grep -c 'duplicate symbol' link-trial.log) duplicate symbols; $b/link-trial.log)"; exit 1; }
if llvm-nm-20 -u link-trial | grep -E ' ?_(IID|CLSID|GUID)_'; then echo "ios/check.sh: interface IDs that nothing defines (above)"; exit 1; fi
echo "ios/check.sh: the trial link of ${#objects[@]} objects has no duplicate symbols"
