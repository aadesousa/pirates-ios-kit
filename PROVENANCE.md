# Where the files of this kit come from

Written on 2026-12-30 for the first commit of this repository.

## In short

- **Our own work is under the MIT licence** (`LICENSE`). It was written for this port, with parts shared with our other iPhone ports, with
  Claude, an AI model made by Anthropic.
- **The project this port is made for is not in the kit.** It is [Pannoniae/pirates](https://github.com/Pannoniae/pirates), called
  upstream here. `setup.sh` downloads it from its own repository to your computer.
- **Upstream has no licence.** Nobody gave us permission for this port, and we can give you no rights to upstream's code.
- **The patches quote a few lines of upstream.** See the next section.
- **Nothing of the game is here:** no program, no game file, no picture, sound or film, no app.

**Rights holders: if you want something here changed or removed, open an issue in this repository, and it will be done.**

## Every file

| Files | Origin | Licence |
|---|---|---|
| `ios/` (all of it), `linux/tests/pathcheck.cpp`, `setup.sh`, `README.md`, `PROVENANCE.md`, `.gitignore`, `.gitattributes` | ours | MIT |
| `ios/icons/*.png` | drawn by `ios/icon.py`: a black flag over the sea. Not taken from the game's art | MIT |
| `patches/*.patch`, added lines | ours, with the exceptions below | MIT |
| `patches/*.patch`, unchanged and removed lines | upstream | **none** |
| `LICENSE` | the MIT text, and a note on what it covers | - |

### The patches

They change 27 of upstream's files. They were made with one line of context on each side of a change, the fewest that still apply safely,
and the function names that git adds to the headings were taken out. In all there are 157 unchanged lines and 18 removed lines of upstream
in them. Some added lines are upstream's own, reworded or moved:

- `3-game.patch`: the main menu's list of lines and actions without the website line, and the text of the box for a disconnected controller;
- `1-build-and-file-names.patch`: the calls of bison and flex, the `clang` command and two names, moved into a condition;
- `2-metal-renderer.patch`: the last line of a test's output.

### What our files follow

| Our file | Follows |
|---|---|
| `ios/CMakeLists.txt` | the structure and compiler settings of upstream's `macos/CMakeLists.txt`, because it builds the same program |
| `ios/build-deps.sh` | the FFmpeg options in upstream's `linux/docker/Dockerfile` |
| `ios/vkd3d/config.h` | the names that vkd3d's own `configure` writes |
| `ios/check.sh` | the names of the settings in LLVM's libc++ (`__config_site`) |
| `ios/setup.h` | the layout of the game's `.FPK` archives and which of its files are needed: facts, no code taken |

## Used by the build, not included

| What | From | Licence |
|---|---|---|
| The upstream project, commit 7dedf4a3bf2548f7b089fc6ff832137ed9e0d14d: the game rebuilt in C++ from the original program, the Metal renderer and the Mac port | `github.com/Pannoniae/pirates`, by `setup.sh` | **none** |
| In it: the game engine Gamebryo in source, headers of Miles, Bink, D3DX and Steamworks, and others | their makers | their own terms, mostly proprietary. **Not covered by us, and we have no rights to pass on** |
| In it: parts of Wine, SDL, bcdec, SADIE II data and others | their projects | their own, in upstream's folders; `ios/build.sh` puts the texts it finds there into the app |
| SDL, FFmpeg (Bink decoding only), vkd3d | their own repositories, by `ios/prepare.sh`, at the versions upstream names, checked by commit | zlib; LGPL 2.1 or later; LGPL 2.1 or later |
| Wine's Windows headers | Ubuntu's package `libwine-dev`, by upstream's `macos/deps/wine-headers.sh`, checked by sha256 | LGPL 2.1 or later |
| The container image with Ubuntu 24.04, clang and other tools | upstream's `linux/docker/Dockerfile` | each package's own |
| Zig 0.17.1, only for `ios/check.sh` | `ziglang.org`, by you | MIT, and those of the headers it carries |
| Xcode and the iOS SDK | Apple | Apple's terms |

**The app you build contains upstream's code, the engine and pictures of upstream (button symbols, controller photos).** It is for you alone
and must not be passed on. That is why there is no app here.

## The game

*Sid Meier's Pirates!* (2004) is by Firaxis Games; the rights belong to Firaxis and 2K / Take-Two Interactive. The game's files come from
your own copy, and you put them on the phone yourself. The kit does not read, change or contain them. It does say which of them have to be there.
