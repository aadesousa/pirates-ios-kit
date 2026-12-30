// The start screen's own logic (setup.h, start_menu.h), run on Linux by ios/check.sh.
#include "../setup.h"
#include "../start_menu.h"

#include <cstdio>
#include <unistd.h>

using namespace pirates_setup;
using namespace std::string_literals;
static int failures;
#define CHECK(x) do { if (!(x)) std::printf("FAILED line %d: %s\n", __LINE__, #x), failures++; } while (0)

static void put(const fs::path& p, const std::string& text) {
    fs::create_directories(p.parent_path());
    std::ofstream(p, std::ios::binary) << text;
}

static std::string word(uint32_t v) { return {(char)v, (char)(v >> 8), (char)(v >> 16), (char)(v >> 24)}; }
// A .FPK of `count` files of 5 bytes, all in the same place.
static std::string fpk(int count) {
    const size_t table = 8 + (size_t)count * (4 + 8 + 8 + 8);
    std::string out = word(2) + word((uint32_t)count);
    for (int i = 0; i < count; i++) out += word(6) + "a_name\0\0"s + std::string(8, 't') + word(5) + word((uint32_t)table);
    return out + "12345";
}
// The whole game, small; `count` files in each Pak.
static void whole(const fs::path& folder, int count) {
    for (int i = 0; i < kPakCount; i++) put(folder / "Assets" / ("Pak" + std::to_string(i) + ".FPK"), fpk(count));
    put(folder / "Assets" / "lang0.FPK", fpk(2));
    put(folder / "Assets" / "Shaders" / "FX" / "DX9" / "a.psh", "x");
}

static void files(const fs::path& top) {
    fs::path docs = top / "none";
    fs::create_directories(docs / "Saves");
    CHECK(!find_game(docs).ready() && find_game(docs).problem.find("not here") != std::string::npos);
    CHECK(!find_game(top / "no such folder").ready());

    docs = top / "loose";
    put(docs / "PAK0.fpk", "x");
    CHECK(find_game(docs).problem.find("not in a folder named Assets") != std::string::npos);

    docs = top / "partial";
    put(docs / "Assets" / "Pak1.FPK", "x");
    CHECK(find_game(docs).problem.find("incomplete") != std::string::npos);

    docs = top / "good";
    whole(docs, 3);
    fs::rename(docs / "Assets", docs / "assets");  // letter case does not matter
    fs::rename(docs / "assets" / "Pak0.FPK", docs / "assets" / "pak0.fpk");
    put(docs / "assets" / "Bink" / "Logos.bik", "123");
    Game g = find_game(docs);
    CHECK(g.ready() && g.folder == docs && g.archives.size() == 10 && g.movies.size() == 1 && g.bytes == 9 * 97 + 69 + 1 + 3);
    CHECK(g.without.find("Sounds") != std::string::npos && g.without.find("custom") != std::string::npos && g.without.find("Bink") == std::string::npos);
    put(docs / "assets" / "Sounds" / "a.wav", "1"), put(docs / "Custom" / "a.dds", "1");
    CHECK(find_game(docs).ready() && find_game(docs).without.empty());

    // Each needed part is named when it is not there.
    fs::remove(docs / "assets" / "Pak3.FPK"), fs::remove(docs / "assets" / "Pak8.FPK");
    CHECK(find_game(docs).problem == "The copy is incomplete. Missing in Assets: Pak3.FPK and Pak8.FPK.");
    fs::remove_all(docs / "assets" / "Shaders"), fs::remove(docs / "assets" / "lang0.FPK");
    CHECK(find_game(docs).problem == "The copy is incomplete. Missing in Assets: Pak3.FPK, Pak8.FPK, lang0.FPK and the folder Shaders.");

    // Other archives with all the files in them are taken.
    docs = top / "other";
    whole(docs, 1);
    for (int i = 1; i < kPakCount; i++) fs::remove(docs / "Assets" / ("Pak" + std::to_string(i) + ".FPK"));
    CHECK(!find_game(docs).ready());
    put(docs / "Assets" / "Pak0.FPK", fpk(kPakFiles));
    CHECK(find_game(docs).ready());

    docs = top / "nested";
    whole(docs / "Pirates!", 1);
    put(docs / "Saves" / "Assets" / "Pak0.FPK", "1");  // never looked at
    g = find_game(docs);
    CHECK(g.ready() && g.folder == docs / "Pirates!");

    // Copies that did not finish: empty, cut in the files, cut in the table; and something else altogether.
    const fs::path pak = docs / "Pirates!" / "Assets" / "Pak1.FPK";
    for (const std::string& bad : {""s, fpk(3).substr(0, fpk(3).size() - 1), fpk(3).substr(0, 40), "no archive at all"s}) {
        put(pak, bad);
        CHECK(fpk_files(pak) == -1 && find_game(docs).problem.rfind("Not whole: Pak1.FPK.", 0) == 0);
    }
    put(pak, fpk(3));
    CHECK(fpk_files(pak) == 3 && find_game(docs).ready());
}

static void ini(const fs::path& top) {
    // Nothing yet: the defaults, and both groups are made.
    Choices c = read_choices("");
    CHECK(c.skip_logos && !c.skip_films && c.vibration && c.picture == 100);
    std::string text = write_choices("", c);
    CHECK(text.find("[User Settings]\nSkipIntro = 1\n") != std::string::npos && ini_get(text, "Modern", "RenderScale") == "1.00");
    CHECK(write_choices(text, c) == text);
    // As the game writes it: other keys, order, line ends and later groups stay.
    const std::string game = "[User Settings]\r\nWindowWidth = 2868\r\nSkipIntro = 0\r\n\r\n[Modern]\r\nVibration = 1\r\nVSync = 1\r\n[Fixes]\r\nA = 1\r\n";
    c = read_choices(game);
    CHECK(!c.skip_logos);
    c.vibration = false, c.picture = 75, c.skip_films = true;
    text = write_choices(game, c);
    CHECK(text == "[User Settings]\r\nWindowWidth = 2868\r\nSkipIntro = 0\r\nSkipMovie = 1\r\n\r\n[Modern]\r\nVibration = 0\r\nVSync = 1\r\nRenderScale = 0.75\r\n[Fixes]\r\nA = 1\r\n");
    c = read_choices(text);
    CHECK(!c.vibration && c.picture == 75 && c.skip_films);
    CHECK(read_choices("[modern]\nrenderscale=0.6\n").picture == 60 && read_choices("[Modern]\nRenderScale = 9\n").picture == 100);
    CHECK(read_choices("[Other]\nVibration = 0\n").vibration);
    CHECK(next_picture(100) == 75 && next_picture(75) == 60 && next_picture(60) == 100 && next_picture(33) == 100);
    CHECK(write_file(top / "Config.ini", text) && read_file(top / "Config.ini") == text && !fs::exists(top / "Config.ini.tmp"));
    CHECK(!write_file(top / "no" / "such" / "f", "x"));
}

static void menu() {
    using namespace start_menu;
    Menu m;
    Raw r;
    r.a = true;
    CHECK(!m.poll(r, 5).main);  // held since before
    r.a = false, m.poll(r, 5);
    r.dpad_y = -1;
    CHECK(m.poll(r, 5).selected == 1 && m.poll(r, 5).selected == 1);
    r = {}, m.poll(r, 5);
    r.a = true;
    CHECK(m.poll(r, 5).chosen == 1);
    r = {}, m.poll(r, 5);
    r.stick_x = 0.9f;
    CHECK(m.poll(r, 5).side == 1);
    r = {}, m.poll(r, 5);
    r.start = true;
    CHECK(m.poll(r, 5).main);
    r = {}, m.poll(r, 5);
    for (int i = 0; i < 9; i++) r.down = true, m.poll(r, 5), r.down = false, m.poll(r, 5);
    CHECK(m.selected() == 4);
}

int main(int argc, char** argv) {
    if (argc > 1) {  // a real copy: setup_test FOLDER
        const Game g = find_game(argv[1]);
        std::printf("folder %s, %zu archives, %zu films, %llu bytes\nproblem: %s\nwithout: %s\n", g.folder.c_str(), g.archives.size(),
                    g.movies.size(), (unsigned long long)g.bytes, g.problem.c_str(), g.without.c_str());
        return !g.ready();
    }
    char name[] = "/tmp/pirates-setup-XXXXXX";
    const fs::path top = mkdtemp(name);
    files(top), ini(top), menu();
    fs::remove_all(top);
    std::printf("setup_test: %s\n", failures ? "FAILED" : "ok");
    return failures != 0;
}
