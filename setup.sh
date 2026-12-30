#!/bin/bash
# Fetches the upstream project at one fixed commit, applies our patches to it and copies our files into it.
#   ./setup.sh             into the folder pirates beside this file
#   ./setup.sh FOLDER      into another folder
# Safe to run again: what is there already is checked and kept. Our own files (ios/, linux/tests/pathcheck.cpp) are
# copied again each time.
set -euo pipefail
url=https://github.com/Pannoniae/pirates
commit=7dedf4a3bf2548f7b089fc6ff832137ed9e0d14d
kit=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dir=${1:-$kit/pirates}
stop() { echo "setup.sh: $*" >&2; exit 1; }

command -v git > /dev/null || stop "git is missing"
for need in ios/build.sh ios/prepare.sh linux/tests/pathcheck.cpp patches/1-build-and-file-names.patch patches/2-metal-renderer.patch patches/3-game.patch; do
    [ -f "$kit/$need" ] || stop "$need is missing: this copy of the kit is not complete"
done
if [ -e "$dir" ] && [ ! -e "$dir/.git" ] && [ -n "$(ls -A "$dir")" ]; then
    stop "$dir is there already and is not a git repository: move it away, or name another folder"
fi
mkdir -p "$dir"
dir=$(cd "$dir" && pwd)
[ -e "$dir/.git" ] || git init -q "$dir"
git -C "$dir" config core.autocrlf false    # some files must keep their Windows line ends

if ! have=$(git -C "$dir" rev-parse -q --verify HEAD); then
    echo "fetching $url at ${commit:0:7} (about 500 MB, 1.8 GB unpacked)"
    git -C "$dir" fetch --depth 1 "$url" "$commit" ||
        stop "the upstream project could not be fetched. No connection, or it is no longer there; we have no copy to give."
    git -C "$dir" checkout -q -f --detach "$commit"
    have=$(git -C "$dir" rev-parse HEAD)
fi
[ "$have" = "$commit" ] || stop "$dir is at commit $have, not $commit: the patches fit that one only. Move it away, or name another folder"

for patch in "$kit"/patches/*.patch; do
    name=$(basename "$patch")
    if git -C "$dir" apply --reverse --check "$patch" 2> /dev/null; then
        echo "$name: applied already"
    elif git -C "$dir" apply --check "$patch"; then
        git -C "$dir" apply --whitespace=nowarn "$patch"
        echo "$name: applied"
    else
        stop "$name does not fit: files in $dir were changed. Move the folder away, or name another one"
    fi
done
mkdir -p "$dir/ios" "$dir/linux/tests"
cp -R "$kit/ios/." "$dir/ios/"
cp "$kit/linux/tests/pathcheck.cpp" "$dir/linux/tests/"
echo "ready: $dir"
echo "next, in that folder: ios/prepare.sh on Linux, then ios/build.sh on the Mac (README.md, steps 2 and 3)"
