# Sid Meier's Pirates! (2004) on iPhone: build kit

Builds an iPhone app of the 64-bit rebuild of *Sid Meier's Pirates!* by [Pannoniae and contributors](https://github.com/Pannoniae/pirates).
This kit holds only what we wrote for the iPhone. A script fetches the rebuild itself from its own repository to your computer, and the
game's files come from your own copy of the game.

- **Unofficial.** Not made, approved or supported by Firaxis, 2K, Take-Two, Apple or the pirates64 project. Please do not report problems of
  this port to them.
- **It works on a real iPhone.** The first build was played with a controller on an iPhone with the A19 Pro chip and iOS 27, and its player
  reports that it worked well. That was one phone, and not every part of the game. See [What was tested](#what-was-tested).
- **No game files and no app are offered here.** The app you build contains code that nobody has licensed to you or us.
  **Do not share it.**
- **A game controller is required.** There are no touch controls.
- **You need a Mac, and for one step a Linux computer** (or a virtual machine) with Docker.

## What you need

| | Notes |
|---|---|
| Your own copy of *Sid Meier's Pirates!* (2004) for Windows | the Steam version was used. The GOG version should work and has not been tried |
| An iPhone with the **A17 Pro chip or newer** (iPhone 15 Pro, any iPhone 16 or later), iOS 17 or newer | older chips cannot read the game's textures; the app says so and does not start the game. 2 GB free |
| A game controller that iOS supports | Xbox, PlayStation, Backbone or another MFi controller |
| A Mac with Xcode and its Metal toolchain | Xcode 26.6 on an Intel Mac was used. `xcodebuild -downloadComponent MetalToolchain` fetches the toolchain. Also `brew install cmake ninja` (CMake 3.25 or newer) |
| Linux on x86-64 with Docker | for step 2 only. Also Git, Python 3.11 or newer, `curl`, `ar`, `shasum`, `tar` and `zstd` |
| A sideloading program | SideStore, AltStore, Sideloadly or similar, which signs the app with your Apple ID |
| Disk space | about 5 GB on the Mac besides Xcode, about 8 GB on Linux (3 GB of it the container image) |

## Step 1: get the kit and the rebuild

On the Mac **and** on the Linux computer:

```bash
git clone https://github.com/aadesousa/pirates-ios-kit.git
cd pirates-ios-kit
./setup.sh
```

It downloads the rebuild at the one commit the patches are made for (`7dedf4a`, about 500 MB) into the folder `pirates`, checks it, applies the
patches and copies our files into it. It can be run again at any time. Everything below is typed in that folder:

```bash
cd pirates
```

## Step 2: on Linux, prepare what the Mac cannot make

```bash
docker build -t pirates64-linux-build linux/docker     # once; a long build
ios/prepare.sh                                         # J=8 ios/prepare.sh uses 8 processor cores instead of 3
tar czf prepared.tar.gz build/gamebryo build/macos-deps build/ios-prep
```

Copy `prepared.tar.gz` into the folder `pirates` on the Mac and unpack it there with `tar xzf prepared.tar.gz`.

## Step 3: on the Mac, build the app

```bash
ios/build.sh                                           # J=8 ios/build.sh for 8 compiler jobs instead of 4
```

The result is `out/Pirates.ipa`, not signed. The last lines must say `ipa check: OK`. If something fails, fix it and run the same command again:
finished parts are kept.

## Step 4: install it and copy the game's files

1. Give `Pirates.ipa` to your sideloading program. With a free Apple ID the app has to be signed again every 7 days; saved games stay if you
   install over the old app.
2. Start the app once. It says which files are missing.
3. In the game's folder on your PC (Steam: right click on the game, *Manage*, *Browse local files*) there are the folders `Assets` and `custom`.
   Copy **both, whole**, into the app's folder: in the Files app under *On My iPhone > Pirates*, or by cable with the Finder (Mac) or Apple
   Devices (Windows). It is about 1.3 GB.
4. Press A on *Check again*, then on *Start*.

| In the app's folder | Without it |
|---|---|
| `Assets/Pak0.FPK` to `Pak8.FPK`, `Assets/lang0.FPK`, `Assets/Shaders` | the game does not start; the start screen names what is missing or was cut short |
| `Assets/Sounds` | no sound |
| `Assets/Bink` | no films |
| `Assets/Interface` | no mouse pointers of its own |
| `custom` | the extra sails and flags under Options are missing |

## Playing

**Controls.** In menus A confirms and B goes back, on a PlayStation controller the buttons in the same places. In the game a bar at the bottom of
the screen shows the buttons, and *Options > Controller Layout* shows them all for every scene. Start opens the pause menu, View (Back) the
map at sea and on land. Names are picked from a grid of letters.

**The start screen** has these switches, worked with the controller or by a tap:

| Setting | At first | |
|---|---|---|
| Skip the company logos | On | |
| Skip every film | Off | |
| Phone vibration | On | the phone itself shakes, for controllers without motors |
| Picture | Full sharpness | 75% or 60% draws fewer pixels, for a cooler phone |

Everything else is in the game's own Options.

**Leaving the app.** The game pauses, and in a scene with action it waits with *Welcome back* until you press A. Because iOS may end an app
in the background, it also saves when you leave at sea or ashore, or in the pause menu there. That save is called **leaving**: it is the first
line under the game's own places on the load page. It is **not** made in a town, in a fight, while a question is open, or in an Iron-man
career. Then the last arrival, quick or ordinary save is what you have.

**Files.** Saved games are in `Saves/My Games/Sid Meier's Pirates!/` in the app's folder, settings in `Config.ini`, logs in `log.txt`,
`log-before.txt` (the run before) and `graphics.log`. Deleting the app deletes them all.

## What was tested

With the port this kit was made from, on 2026-12-28 (the phone: between then and 2026-12-30):

- **A real iPhone** (A19 Pro, iOS 27), with a Steam copy and a controller: its player reports that the game worked well. Which scenes were
  played was not written down.
- **iPhone Simulator** (iPhone 17 Pro Max, iOS 26.5, on an Intel Mac), with a Steam copy and a scripted controller, looking at pictures: the start
  screen, menu, a new career with the letter grid, town, governor, sailing, map, a sea battle, a duel, a dance, saving and loading, pulling the
  controller out, leaving the app at sea and coming back with the *leaving* save. There was no sound in these runs.
- **The renderer's own checks** there: most pass. 5 checks of edge smoothing (MSAA) fail because the Simulator lacks 2x MSAA; 1 more fails
  for a reason we did not find, with a setting the app does not use.
- **Linux**, with the same files and another renderer: menu, new career, town, sea, map, sea battle.
- The app was built for the iPhone with Xcode and passed `ios/check-ipa.sh`.

This kit itself, on 2026-12-30:

- `setup.sh` was run on Linux: the result is, file by file, the same source the working app was built from, but for the bundle identifier and small
  changes to the scripts. It stops with a message when the folder is in the way, is at another commit, or a file of the kit is missing.
- `ios/prepare.sh` (step 2) ran through there.
- **Not run:** `docker build` (an image made earlier from the same recipe was used), and everything on a Mac with the kit's own copy: `ios/build.sh`
  and the Simulator scripts. The kit has another bundle identifier than the app that was built, and a few more checks for missing tools.

Not tested anywhere, as far as we know:

- other iPhones than the one above, and measured figures for speed, heat and memory
- a GOG copy; boarding, land battles, sneaking, treasure hunts and the later part of a career; leaving the app in a duel
- an Apple Silicon Mac, other Xcode versions, an iPad

If you try it, an issue here that says how it went is welcome, good or bad.

## Known problems

- The renderer was made for Macs and has run on one iPhone model. If the picture is wrong or black on the phone, `graphics.log` is the first place to look.
- Small texts, such as the names of trade goods, are tiny on a phone. There is no setting for it.
- During a long load the game does not listen to iOS. Leaving the app at that moment may end it.
- Once the picture was black at the end of a sea battle in the Simulator; the menu came afterwards. It was not seen again and the cause is not known.
- The line for the publisher's website and the options for windows, mouse and keyboard are left out on purpose.

**Reporting a problem:** open an issue here with your iPhone model, iOS version, controller, what happened where, and `log.txt` (or
`log-before.txt`) and `graphics.log`. **Never post game files or the app, and do not ask for them.**

## For developers

- `patches/`: our changes to the rebuild's files, by folder: `linux/`, `macos/`, `src/`. Nearly all of them are under `#if defined(PIRATES_IOS)`.
- `ios/shell.mm`, `setup.h`, `start_menu.h`: log, start screen, folders. `ios/haptics.mm`: vibration. `ios/icon.py`: draws the icon.
- `ios/check.sh ZIG_LIB_DIR` on Linux, after step 2: compiles all C and C++ for the iPhone, links it as a trial and tests the start screen's
  logic. It needs the folder `lib` of [Zig](https://ziglang.org/download/) 0.17.1 for Apple's open headers. The Objective-C++ files are left to the Mac.
- `linux/tests/pathcheck.cpp`: file names on iOS, tested on Linux. Its first lines say how.
- `ios/sim.sh`, `ios/sim-test.sh`, `ios/sim-game.sh`: the Simulator build for an Intel Mac, the renderer's checks, and a scripted game.
- `setup.sh` copies `ios/` over the copy in `pirates/ios` each time: make your changes in the kit's `ios/`.

## Credits and licence

- **[Pannoniae](https://github.com/Pannoniae/pirates) and contributors** rebuilt the game as a 64-bit program, with widescreen and the whole
  controller support that this port relies on.
- **[scottso](https://github.com/scottso)** made its Mac port and the Direct3D 9 renderer on Metal. They are the base of this port.
- That project thanks Adam Milazzo and others for the work before it; see its README.
- [SDL](https://libsdl.org), [FFmpeg](https://ffmpeg.org), [vkd3d](https://gitlab.winehq.org/wine/vkd3d) and [Wine](https://www.winehq.org).
- *Sid Meier's Pirates!* is by Firaxis Games and belongs to its owners.

MIT for **our own files and lines only**, see [LICENSE](LICENSE). The rebuild has no licence, and it includes middleware of other companies
that neither we nor this licence cover. [PROVENANCE.md](PROVENANCE.md) has the details. **Rights holders who want something removed: please open an
issue.**
