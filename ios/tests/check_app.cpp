// The app around one of the renderer's checks (macos/tests/*check, whose main is renamed PiratesCheckMain) in the iOS
// Simulator: SDL's delegate calls main here, as it calls the game's. ios/sim.sh reads the last line.
#include <SDL3/SDL_main.h>

#include <unistd.h>

#include <cstdio>

#ifdef CHECK_HAS_ARGUMENTS
int PiratesCheckMain(int argc, char** argv);
#else
int PiratesCheckMain();
#endif

void SdlHoldWhileInBackground() {}  // the game's (src/platform/SdlHost.cpp), which the renderer calls

int main(int argc, char* argv[]) {
    std::setvbuf(stdout, nullptr, _IOLBF, 0);
#ifdef CHECK_HAS_ARGUMENTS
    const int code = PiratesCheckMain(argc, argv);
#else
    (void)argc, (void)argv;
    const int code = PiratesCheckMain();
#endif
    std::printf("CHECK %s ended with %d\n", CHECK_NAME, code);
    std::fflush(nullptr);
    _exit(code);
}
