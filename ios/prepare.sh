#!/bin/bash
# On Linux, once: everything the Mac needs that is generated or fetched, so that it needs neither bison, flex, widl,
# autoconf nor the network.
#   build/gamebryo/src                 the engine's working copy (tools/gamebryo/port.py and the engine patches)
#   build/macos-deps/wine              Wine's Windows headers
#   build/casefix                      for the check on Linux only (the Mac's disk ignores letter case)
#   build/ios-prep/vkd3d               vkd3d 2.2's sources with everything its own build generates
#   build/ios-prep/asmshader           the bison and flex output of linux/d3dx' shader assembler
#   build/ios-prep/src/{SDL,ffmpeg}    the libraries' sources, at the pins of macos/deps/build-deps.sh
# Needs docker, Python 3.11, curl, ar, shasum, a tar that reads zstd, and the image pirates64-linux-build
# (docker build -t pirates64-linux-build linux/docker).   J=3: jobs
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD prep=$PWD/build/ios-prep
if [ -z "${IN_BOX:-}" ]; then
    for need in docker python3 curl ar shasum tar zstd; do command -v $need > /dev/null || { echo "$need is missing"; exit 1; }; done
    python3 -c 'import tomllib' 2> /dev/null || { echo "python3 is too old: 3.11 or newer is needed"; exit 1; }
    docker image inspect pirates64-linux-build > /dev/null 2>&1 ||
        { echo "docker does not run, or its image is missing: docker build -t pirates64-linux-build linux/docker"; exit 1; }
    [ -d build/gamebryo/src/CoreLibs ] || {
        python3 tools/gamebryo/port.py prepare
        python3 linux/tools/enginepatch.py apply
        python3 linux/tools/enginepatch.py apply-mac
    }
    macos/deps/wine-headers.sh
    [ -d build/casefix ] || python3 linux/tools/casefix.py build/macos-deps/wine/include/wine/windows
    exec docker run --rm --init -u "$(id -u):$(id -g)" -e IN_BOX=1 -e J="${J:-3}" -e HOME=/tmp -v "$root:$root" --cpus "${J:-3}" --memory 4g \
        pirates64-linux-build nice -n 15 bash "$root/ios/prepare.sh"
fi
pin() { grep -oE "$1=[0-9a-z.-]+" macos/deps/build-deps.sh | head -1 | cut -d= -f2; }
clone() {  # url tag commit folder: a pinned tag, checked against the pinned commit (tags can move)
    rm -rf "$4"
    git clone -q --depth 1 -b "$2" "$1" "$4"
    [ "$(git -C "$4" rev-parse HEAD)" = "$3" ] || { echo "$1: $2 is not commit $3" >&2; exit 1; }
}
mkdir -p "$prep/src"
if [ ! -f "$prep/asmshader/done" ]; then
    out=$prep/asmshader; rm -rf "$out"; mkdir -p "$out"
    in=linux/d3dx/wine/d3dcompiler_43
    bison -d --defines="$out/asmshader.tab.h" -o "$out/asmshader.tab.c" "$in/asmshader.y"
    flex -o "$out/asmshader.yy.c" "$in/asmshader.l"
    touch "$out/done"
fi
if [ ! -f "$prep/vkd3d/done" ]; then
    work=$(mktemp -d); out=$prep/vkd3d; rm -rf "$out"
    clone https://gitlab.winehq.org/wine/vkd3d.git "$(pin VKD3D_TAG)" "$(pin VKD3D_SHA)" "$work/vkd3d"
    (
        cd "$work/vkd3d" && ./autogen.sh &&
        ./configure WIDL=/usr/bin/widl-stable --disable-tests --disable-demos --disable-doc --enable-static --disable-shared &&
        make -j"${J:-3}"  # all of it: that also makes the generated headers, in the right order
    ) > "$prep/vkd3d.log" 2>&1 || { tail -30 "$prep/vkd3d.log"; exit 1; }
    mkdir -p "$out/khronos" "$out/libs"
    cp -r "$work/vkd3d/include" "$out/"
    cp -r "$work/vkd3d/libs/vkd3d-shader" "$work/vkd3d/libs/vkd3d-common" "$out/libs/"
    cp "$work/vkd3d/COPYING" "$work/vkd3d/LICENSE" "$out/"
    cp -r /usr/include/spirv /usr/include/vulkan /usr/include/vk_video "$out/khronos/"
    rm -f "$out/include/config.h"  # ours is ios/vkd3d/config.h
    find "$out" \( -name '*.o' -o -name '*.lo' -o -name '*.la' -o -name '*.a' -o -name .libs -o -name .deps -o -name .dirstamp \) -prune -exec rm -rf {} +
    for f in include/vkd3d_d3dx9shader.h include/private/vkd3d_version.h include/private/spirv_grammar.h libs/vkd3d-shader/hlsl.tab.c \
             libs/vkd3d-shader/hlsl.yy.c libs/vkd3d-shader/preproc.tab.c libs/vkd3d-shader/preproc.yy.c; do
        [ -s "$out/$f" ] || { echo "vkd3d: $f was not generated"; exit 1; }
    done
    rm -rf "$work"; touch "$out/done"
fi
if [ ! -f "$prep/src/SDL/done" ]; then
    clone https://github.com/libsdl-org/SDL "$(pin SDL_TAG)" "$(pin SDL_SHA)" "$prep/src/SDL"
    rm -rf "$prep/src/SDL/.git"; touch "$prep/src/SDL/done"
fi
if [ ! -f "$prep/src/ffmpeg/done" ]; then
    clone https://github.com/FFmpeg/FFmpeg "$(pin FFMPEG_TAG)" "$(pin FFMPEG_SHA)" "$prep/src/ffmpeg"
    rm -rf "$prep/src/ffmpeg/.git"; touch "$prep/src/ffmpeg/done"
fi
echo "prepared: $(du -sh "$prep" | cut -f1) in $prep"
