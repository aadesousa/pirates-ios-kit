// What the start screen knows about the player's files, apart from UIKit so that it is tested on Linux
// (ios/tests/setup_test.cpp).
//
//   Documents/Assets/Pak0.FPK ...            the player's own copy of the game (or one folder down: Documents/<any>/Assets)
//   Documents/custom/                        beside Assets, if wanted: the sails and flags of Options, Modify Your Ship's Sails
//   Documents/Config.ini                     the game's settings; the start screen's switches are in it too
//   Documents/Saves/My Games/Sid Meier's Pirates!/   the saved games
//   Documents/log.txt, log-before.txt, graphics.log
//
// File names are matched whatever their letter case, as Windows does.
#pragma once
#include <algorithm>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

namespace pirates_setup {
namespace fs = std::filesystem;

inline std::string lower(std::string s) {
    for (char& c : s) c = (char)std::tolower((unsigned char)c);
    return s;
}
inline std::string trim(const std::string& s) {
    const size_t first = s.find_first_not_of(" \t\r\n"), last = s.find_last_not_of(" \t\r\n");
    return first == std::string::npos ? "" : s.substr(first, last - first + 1);
}

// The entry of `dir` whose name is `name` in any case; empty if there is none.
inline fs::path find_ci(const fs::path& dir, const std::string& name) {
    std::error_code ec;
    if (fs::exists(dir / name, ec)) return dir / name;
    const std::string want = lower(name);
    for (fs::directory_iterator it(dir, ec), end; !ec && it != end; it.increment(ec))
        if (lower(it->path().filename().string()) == want) return it->path();
    return {};
}

inline std::string read_file(const fs::path& p) {
    std::ifstream in(p, std::ios::binary);
    std::stringstream ss;
    ss << in.rdbuf();
    return ss.str();
}
inline bool write_file(const fs::path& p, const std::string& text) {
    const fs::path tmp = p.string() + ".tmp";
    {
        std::ofstream out(tmp, std::ios::binary | std::ios::trunc);
        out << text;
        out.flush();
        if (!out.good()) return false;
    }
    std::error_code ec;
    fs::rename(tmp, p, ec);
    return !ec;
}

// ---- The game's files
struct Game {
    fs::path folder;                   // holds Assets; empty when the game was not found
    std::vector<std::string> archives; // the .FPK files in Assets, sorted
    std::vector<std::string> movies;   // the .bik files anywhere in Assets, sorted
    uint64_t bytes = 0;                // of everything in Assets
    std::string problem;               // what is wrong, for the player; empty when the game can start
    std::string without;               // what is missing that the game runs without, for the player
    bool ready() const { return problem.empty(); }
};

inline bool has_ending(const fs::path& p, const char* ending) { return lower(p.extension().string()) == ending; }

// The number of files in a .FPK archive; -1 when the archive is cut short or is none. (The file: version, count, then for
// each file its name's length and name, padded to 4, its time, size and place: src/core/AssetIndex.cpp.)
inline int fpk_files(const fs::path& p) {
    std::error_code ec;
    const uint64_t length = fs::file_size(p, ec);
    std::ifstream in(p, std::ios::binary);
    const auto number = [&in]() {
        unsigned char b[4] = {};
        in.read((char*)b, 4);
        return (uint32_t)b[0] | (uint32_t)b[1] << 8 | (uint32_t)b[2] << 16 | (uint32_t)b[3] << 24;
    };
    number();
    const uint32_t count = number();
    if (ec || !in || count > 100000) return -1;
    for (uint32_t i = 0; i < count; i++) {
        const uint32_t name = number();
        if (!in || name == 0 || name > 1000) return -1;
        in.ignore((std::streamsize)((name + 3) & ~3u) + 8);
        const uint64_t size = number(), place = number();
        if (!in || place + size > length) return -1;
    }
    return (int)count;
}

// What the game needs, found by leaving out one part at a time of a Steam copy (2026-12-28): without any one of
// Pak0 to Pak7 or without Shaders it crashes at the start; without lang0 it hangs at a new career; Pak8 was not missed in a
// short run, but holds pieces of the duels, dances and towns. It runs without Sounds (silent), Bink (no films), Interface
// (mouse pointers) and custom.
constexpr int kPakCount = 9;        // Pak0 to Pak8
constexpr int kPakFiles = 15105;    // in them all; a copy with other archives (GOG?) is taken when it holds as many

inline std::string list_of(const std::vector<std::string>& names) {
    std::string out;
    for (size_t i = 0; i < names.size(); i++) out += (i == 0 ? "" : i + 1 == names.size() ? " and " : ", ") + names[i];
    return out;
}

// `docs`: the app's Documents.
inline Game find_game(const fs::path& docs) {
    Game game;
    std::error_code ec;
    fs::path assets;
    std::vector<fs::path> places = {docs};
    for (fs::directory_iterator it(docs, ec), end; !ec && it != end; it.increment(ec))
        if (it->is_directory(ec) && lower(it->path().filename().string()) != "saves") places.push_back(it->path());
    std::sort(places.begin() + 1, places.end());
    fs::path without_pak;  // an Assets folder that lacks its main archive
    bool loose_pak = false;
    for (const fs::path& place : places) {
        const fs::path here = find_ci(place, "Assets");
        std::error_code e;
        if (!here.empty() && fs::is_directory(here, e)) {
            if (!find_ci(here, "Pak0.FPK").empty()) {
                game.folder = place, assets = here;
                break;
            }
            if (without_pak.empty()) without_pak = here;
        }
        // Pak0.FPK copied without the Assets folder around it.
        if (lower(place.filename().string()) != "assets" && !find_ci(place, "Pak0.FPK").empty()) loose_pak = true;
    }
    if (assets.empty()) {
        if (!without_pak.empty())
            game.problem = "The folder " + without_pak.filename().string() + " is there, but Pak0.FPK is missing in it. The copy is incomplete.";
        else if (loose_pak)
            game.problem = "Pak0.FPK is there, but not in a folder named Assets. Copy the whole Assets folder, not the files in it.";
        else
            game.problem = "The game's Assets folder is not here yet.";
        return game;
    }
    for (fs::recursive_directory_iterator it(assets, fs::directory_options::skip_permission_denied, ec), end; !ec && it != end; it.increment(ec)) {
        std::error_code e;
        if (!it->is_regular_file(e)) continue;
        const uint64_t size = it->file_size(e);
        if (!e) game.bytes += size;
        const std::string name = it->path().filename().string();
        if (has_ending(it->path(), ".fpk") && it.depth() == 0) {
            game.archives.push_back(name);
        } else if (has_ending(it->path(), ".bik")) {
            game.movies.push_back(name);
        }
    }
    std::sort(game.archives.begin(), game.archives.end());
    std::sort(game.movies.begin(), game.movies.end());

    std::vector<std::string> missing, broken, without;
    int pak_files = 0;
    for (const std::string& name : game.archives) {
        const int files = fpk_files(assets / name);
        if (files < 0) broken.push_back(name);
        else if (lower(name).rfind("pak", 0) == 0) pak_files += files;
    }
    const auto lacks = [&](const char* name) { return find_ci(assets, name).empty(); };
    if (pak_files < kPakFiles)
        for (int i = 0; i < kPakCount; i++) {
            const std::string name = "Pak" + std::to_string(i) + ".FPK";
            if (lacks(name.c_str())) missing.push_back(name);
        }
    if (lacks("lang0.FPK")) missing.push_back("lang0.FPK");
    const fs::path shaders = find_ci(assets, "Shaders");
    if (shaders.empty() || find_ci(shaders, "FX").empty() || find_ci(find_ci(shaders, "FX"), "DX9").empty()) missing.push_back("the folder Shaders");
    if (!missing.empty()) game.problem = "The copy is incomplete. Missing in Assets: " + list_of(missing) + ".";
    if (!broken.empty())
        game.problem += (missing.empty() ? "" : " ") + std::string("Not whole: ") + list_of(broken) +
                        ". The copy did not finish or is still going on: wait, or copy again.";
    if (lacks("Sounds")) without.push_back("Assets/Sounds (there will be no sound)");
    if (lacks("Bink")) without.push_back("Assets/Bink (there will be no opening films)");
    if (find_ci(game.folder, "custom").empty()) without.push_back("the folder custom (extra sails and flags for Options)");
    if (!without.empty()) game.without = "Not here, but the game runs without: " + list_of(without) + ".";
    return game;
}

// ---- Config.ini
// The value of `key` in `[section]` (names in any case); `found` says whether the key is there.
inline std::string ini_get(const std::string& text, const std::string& section, const std::string& key, bool* found = nullptr) {
    std::stringstream in(text);
    bool inside = false;
    if (found) *found = false;
    for (std::string line; std::getline(in, line);) {
        line = trim(line);
        if (!line.empty() && line[0] == '[') {
            inside = lower(line.substr(0, line.find(']') + 1)) == "[" + lower(section) + "]";
            continue;
        }
        const size_t eq = line.find('=');
        if (!inside || eq == std::string::npos || lower(trim(line.substr(0, eq))) != lower(key)) continue;
        if (found) *found = true;
        return trim(line.substr(eq + 1));
    }
    return {};
}
// The text with `key` in `[section]` set to `value`: the line is changed where it is, or added (with the section).
// Every other line and the line ends stay.
inline std::string ini_set(const std::string& text, const std::string& section, const std::string& key, const std::string& value) {
    const std::string eol = text.find("\r\n") != std::string::npos ? "\r\n" : "\n";
    std::vector<std::string> lines;
    std::stringstream in(text);
    for (std::string line; std::getline(in, line);) {
        if (!line.empty() && line.back() == '\r') line.pop_back();
        lines.push_back(line);
    }
    bool inside = false, done = false;
    size_t add_at = std::string::npos;  // where the key goes if the section has none
    for (size_t i = 0; i < lines.size() && !done; i++) {
        const std::string line = trim(lines[i]);
        if (!line.empty() && line[0] == '[') {
            if (inside) break;
            inside = lower(line.substr(0, line.find(']') + 1)) == "[" + lower(section) + "]";
            if (inside) add_at = i + 1;
            continue;
        }
        if (!inside) continue;
        if (!line.empty()) add_at = i + 1;
        const size_t eq = line.find('=');
        if (eq == std::string::npos || lower(trim(line.substr(0, eq))) != lower(key)) continue;
        lines[i] = trim(line.substr(0, eq)) + " = " + value, done = true;
    }
    if (!done) {
        const std::string line = key + " = " + value;
        if (add_at == std::string::npos) lines.push_back("[" + section + "]"), lines.push_back(line);
        else lines.insert(lines.begin() + (long)add_at, line);
    }
    std::string out;
    for (const std::string& l : lines) out += l + eol;
    return out;
}

// The start screen's choices, read from and written to Config.ini, so that the game's own Options and the start screen
// always agree. A key that is not there has the default here (the game's own, but for the logos).
struct Choices {
    bool skip_logos = true;    // [User Settings] SkipIntro: the two company logos at the start
    bool skip_films = false;   // [User Settings] SkipMovie: every film, the opening's too
    bool vibration = true;     // [Modern] Vibration
    int picture = 100;         // [Modern] RenderScale, in percent of the screen's pixels each way
};
inline bool ini_bool(const std::string& text, const char* section, const char* key, bool fallback) {
    bool found = false;
    const std::string v = ini_get(text, section, key, &found);
    return !found || v.empty() ? fallback : std::atoi(v.c_str()) != 0;  // as the game reads it (IniFile::Parse)
}
inline Choices read_choices(const std::string& text) {
    Choices c;
    c.skip_logos = ini_bool(text, "User Settings", "SkipIntro", c.skip_logos);
    c.skip_films = ini_bool(text, "User Settings", "SkipMovie", c.skip_films);
    c.vibration = ini_bool(text, "Modern", "Vibration", c.vibration);
    bool found = false;
    const double scale = std::atof(ini_get(text, "Modern", "RenderScale", &found).c_str());
    if (found && scale > 0) c.picture = (int)(std::clamp(scale, 0.25, 1.0) * 100 + 0.5);
    return c;
}
// Also makes sure [User Settings] is there: without it the game saves none of its options.
inline std::string write_choices(std::string text, const Choices& c) {
    text = ini_set(text, "User Settings", "SkipIntro", c.skip_logos ? "1" : "0");
    text = ini_set(text, "User Settings", "SkipMovie", c.skip_films ? "1" : "0");
    text = ini_set(text, "Modern", "Vibration", c.vibration ? "1" : "0");
    char scale[16];
    std::snprintf(scale, sizeof scale, "%d.%02d", c.picture / 100, c.picture % 100);
    return ini_set(text, "Modern", "RenderScale", scale);
}
// 100 -> 75 -> 60 -> 100; a value from a hand edit goes to 100.
inline int next_picture(int now) { return now == 100 ? 75 : now == 75 ? 60 : 100; }

}  // namespace pirates_setup
