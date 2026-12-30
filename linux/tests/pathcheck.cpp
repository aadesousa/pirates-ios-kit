// PIRATES_ABSOLUTE_PATHS (linux/winshim/crt.cpp), the iPhone build's way with file names: every name that reaches SDL
// must start at the root, because SDL on iOS takes a relative one in a folder of its own. SDL's file functions are
// stood in for here: they note a relative name as a failure and pass the call on. The game folder has its names in the
// wrong letter case, as a copy from Windows may.
//   configure with -DPIRATES_ABSOLUTE_PATHS=ON, build with --target pathcheck, run build/<dir>/pathcheck
#include <windows.h>

#include <SDL3/SDL.h>
#include <dlfcn.h>
#include <string>
#include <unistd.h>

static int s_failures;
static int s_calls;

static void Seen(const char* function, const char* path) {
    s_calls++;
    if (path == NULL || path[0] != '/') {
        printf("FAILED %s got \"%s\"\n", function, path == NULL ? "(null)" : path);
        s_failures++;
    }
}
template <typename F> static F Real(const char* name) { return (F)dlsym(RTLD_NEXT, name); }

extern "C" {
SDL_DECLSPEC bool SDLCALL SDL_GetPathInfo(const char* path, SDL_PathInfo* info) {
    Seen("SDL_GetPathInfo", path);
    return Real<decltype(&SDL_GetPathInfo)>("SDL_GetPathInfo")(path, info);
}
SDL_DECLSPEC SDL_IOStream* SDLCALL SDL_IOFromFile(const char* path, const char* mode) {
    Seen("SDL_IOFromFile", path);
    return Real<decltype(&SDL_IOFromFile)>("SDL_IOFromFile")(path, mode);
}
SDL_DECLSPEC bool SDLCALL SDL_RemovePath(const char* path) {
    Seen("SDL_RemovePath", path);
    return Real<decltype(&SDL_RemovePath)>("SDL_RemovePath")(path);
}
SDL_DECLSPEC bool SDLCALL SDL_CreateDirectory(const char* path) {
    Seen("SDL_CreateDirectory", path);
    return Real<decltype(&SDL_CreateDirectory)>("SDL_CreateDirectory")(path);
}
SDL_DECLSPEC bool SDLCALL SDL_CopyFile(const char* from, const char* to) {
    Seen("SDL_CopyFile", from);
    Seen("SDL_CopyFile", to);
    return Real<decltype(&SDL_CopyFile)>("SDL_CopyFile")(from, to);
}
SDL_DECLSPEC bool SDLCALL SDL_EnumerateDirectory(const char* path, SDL_EnumerateDirectoryCallback callback, void* data) {
    Seen("SDL_EnumerateDirectory", path);
    return Real<decltype(&SDL_EnumerateDirectory)>("SDL_EnumerateDirectory")(path, callback, data);
}
}

#define CHECK(x)                                          \
    do {                                                  \
        if (!(x)) {                                       \
            printf("FAILED line %d: %s\n", __LINE__, #x); \
            s_failures++;                                 \
        }                                                 \
    } while (0)

static bool Write(const char* name) {
    HANDLE file = CreateFileA(name, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, NULL);
    if (file == INVALID_HANDLE_VALUE) {
        return false;
    }
    DWORD written = 0;
    BOOL wrote = WriteFile(file, "pirates", 7, &written, NULL);
    CloseHandle(file);
    return wrote && written == 7;
}

static int Count(const char* pattern) {
    WIN32_FIND_DATAA data;
    HANDLE find = FindFirstFileA(pattern, &data);
    if (find == INVALID_HANDLE_VALUE) {
        return 0;
    }
    int count = 0;
    do {
        count += data.cFileName[0] != '.';
    } while (FindNextFileA(find, &data));
    FindClose(find);
    return count;
}

int main() {
    char folder[] = "/tmp/pathcheck-XXXXXX";
    if (mkdtemp(folder) == NULL || chdir(folder) != 0) {
        return 2;
    }
    CHECK(CreateDirectoryA("assets", NULL));
    CHECK(CreateDirectoryA("assets\\sub", NULL));
    CHECK(Write("assets\\pak0.fpk"));
    CHECK(Write("assets\\PAK1.FPK"));
    CHECK(Write("assets\\sub\\One.nif"));
    CHECK(Write("KeyMap.ini"));
    CHECK(access((std::string(folder) + "/assets/pak0.fpk").c_str(), F_OK) == 0);

    CHECK(GetFileAttributesA("Assets\\Pak0.FPK") != INVALID_FILE_ATTRIBUTES);
    CHECK(GetFileAttributesA(".\\Assets\\Pak0.FPK") != INVALID_FILE_ATTRIBUTES);
    CHECK(GetFileAttributesA("Assets\\none") == INVALID_FILE_ATTRIBUTES);
    CHECK(GetFileAttributesA("keymap.ini") != INVALID_FILE_ATTRIBUTES);
    CHECK(Count("Assets\\*.FPK") == 2);
    CHECK(Count("Assets\\*") == 3);
    CHECK(Count("Assets\\Sub\\*.*") == 1);
    CHECK(Count("*.INI") == 1);
    CHECK(Count("*") == 2);
    char absolute[MAX_PATH];
    GetCurrentDirectoryA(MAX_PATH, absolute);
    CHECK(Count((std::string(absolute) + "\\Assets\\*.FPK").c_str()) == 2);
    CHECK(GetFileAttributesA((std::string(absolute) + "\\ASSETS\\pak1.fpk").c_str()) != INVALID_FILE_ATTRIBUTES);

    FILE* text = fopen("Assets\\SUB\\one.NIF", "rb");
    CHECK(text != NULL);
    if (text != NULL) {
        fclose(text);
    }
    CHECK(CopyFileA("Assets\\Pak0.FPK", "copy.sav", FALSE));
    CHECK(DeleteFileA("COPY.SAV"));
    CHECK(GetFileAttributesA("copy.sav") == INVALID_FILE_ATTRIBUTES);
    char name[MAX_PATH];
    CHECK(GetTempFileNameA(".", "pir", 0, name) != 0);
    CHECK(DeleteFileA(name));

    chdir("/");
    std::string remove = std::string("rm -r ") + folder;
    if (system(remove.c_str()) != 0) {
        return 2;
    }
    printf("pathcheck: %s, %d SDL file calls\n", s_failures == 0 ? "ok" : "FAILED", s_calls);
    return s_failures == 0 ? 0 : 1;
}
