// ------------------------------------------------------------------------------
//          i18n.cpp - Emulator UI localization (issue #24)
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------
//
//  The GUI is written with English literals. `tr()` maps such a literal to the
//  active language, so adding a translation never changes the layout code:
//
//      ImGui::MenuItem(tr("Open ROM..."));
//
//  Translations are not compiled into the program. Every language has its own
//  JSON file in the `localization` folder next to emulator.exe:
//
//      localization/en.json    {"name": "English",  "strings": { "<English>": "<English>", ... }}
//      localization/ru.json    {"name": "Русский",  "strings": { "<English>": "<Russian>", ... }}
//
//  A missing file or a missing key leaves the English text in place.
// ------------------------------------------------------------------------------

#include "i18n.hpp"

#include <windows.h>

#include <cstdio>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

namespace {

const char* k_file_names[EMU_LANG_COUNT] = {
    "en.json", "ru.json", "uk.json", "es.json"
};

const char* k_default_names[EMU_LANG_COUNT] = {
    "English", "Русский", "Українська", "Español"
};

int g_language = EMU_LANG_ENGLISH;
std::string g_dir;                          // ...\localization
std::string g_names[EMU_LANG_COUNT];        // native names, from the JSON files
std::vector<std::pair<std::string, std::string>> g_strings;  // English -> active

// --- File helpers -------------------------------------------------------------

bool read_file(const std::string& path, std::string& out) {
    FILE* f = fopen(path.c_str(), "rb");
    if (!f) return false;
    char buf[4096];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), f)) > 0) out.append(buf, n);
    fclose(f);
    if (out.size() >= 3 && (unsigned char)out[0] == 0xEF &&
        (unsigned char)out[1] == 0xBB && (unsigned char)out[2] == 0xBF) {
        out.erase(0, 3);  // UTF-8 BOM
    }
    return true;
}

// Folder with the translation files: next to emulator.exe.
void resolve_dir(void) {
    if (!g_dir.empty()) return;

    char buf[MAX_PATH] = "";
    const DWORD len = GetModuleFileNameA(nullptr, buf, MAX_PATH);
    std::string base;
    if (len > 0 && len < MAX_PATH) {
        for (DWORD i = len; i > 0; --i) {
            if (buf[i - 1] == '\\' || buf[i - 1] == '/') {
                base.assign(buf, i - 1);
                break;
            }
        }
    }
    g_dir = base.empty() ? std::string("localization") : (base + "/localization");
}

// --- Small JSON reader --------------------------------------------------------
// The files only hold objects of strings, so a full JSON library is not needed.

void append_utf8(std::string& out, unsigned cp) {
    if (cp < 0x80) {
        out.push_back((char)cp);
    } else if (cp < 0x800) {
        out.push_back((char)(0xC0 | (cp >> 6)));
        out.push_back((char)(0x80 | (cp & 0x3F)));
    } else if (cp < 0x10000) {
        out.push_back((char)(0xE0 | (cp >> 12)));
        out.push_back((char)(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back((char)(0x80 | (cp & 0x3F)));
    } else {
        out.push_back((char)(0xF0 | (cp >> 18)));
        out.push_back((char)(0x80 | ((cp >> 12) & 0x3F)));
        out.push_back((char)(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back((char)(0x80 | (cp & 0x3F)));
    }
}

void skip_ws(const char*& p) {
    while (*p && (unsigned char)*p <= 0x20) ++p;
}

bool parse_hex4(const char*& p, unsigned& value) {
    value = 0;
    for (int i = 0; i < 4; i++) {
        const char h = *p++;
        value <<= 4;
        if (h >= '0' && h <= '9') value |= (unsigned)(h - '0');
        else if (h >= 'a' && h <= 'f') value |= (unsigned)(h - 'a' + 10);
        else if (h >= 'A' && h <= 'F') value |= (unsigned)(h - 'A' + 10);
        else return false;
    }
    return true;
}

bool parse_string(const char*& p, std::string& out) {
    if (*p != '"') return false;
    ++p;
    out.clear();
    while (*p && *p != '"') {
        const char c = *p++;
        if (c != '\\') {
            out.push_back(c);
            continue;
        }
        const char e = *p++;
        switch (e) {
            case 'n':  out.push_back('\n'); break;
            case 't':  out.push_back('\t'); break;
            case 'r':  out.push_back('\r'); break;
            case 'b':  out.push_back('\b'); break;
            case 'f':  out.push_back('\f'); break;
            case '/':  out.push_back('/');  break;
            case '\\': out.push_back('\\'); break;
            case '"':  out.push_back('"');  break;
            case 'u': {
                unsigned cp = 0;
                if (!parse_hex4(p, cp)) return false;
                if (cp >= 0xD800 && cp <= 0xDBFF && p[0] == '\\' && p[1] == 'u') {
                    const char* save = p;
                    p += 2;
                    unsigned low = 0;
                    if (parse_hex4(p, low) && low >= 0xDC00 && low <= 0xDFFF) {
                        cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00);
                    } else {
                        p = save;
                    }
                }
                append_utf8(out, cp);
                break;
            }
            default: return false;
        }
    }
    if (*p != '"') return false;
    ++p;
    return true;
}

// Move past a value we do not use (number, bool, nested object or array).
void skip_value(const char*& p) {
    skip_ws(p);
    if (*p == '"') {
        std::string ignored;
        parse_string(p, ignored);
        return;
    }
    if (*p == '{' || *p == '[') {
        int depth = 0;
        bool in_string = false;
        while (*p) {
            const char c = *p;
            if (in_string) {
                if (c == '\\' && p[1]) { p += 2; continue; }
                if (c == '"') in_string = false;
                ++p;
                continue;
            }
            if (c == '"') { in_string = true; ++p; continue; }
            if (c == '{' || c == '[') depth++;
            else if (c == '}' || c == ']') {
                depth--;
                if (depth == 0) { ++p; return; }
            }
            ++p;
        }
        return;
    }
    while (*p && *p != ',' && *p != '}' && *p != ']') ++p;
}

// Read one language file. `strings` and `name` may be null.
bool parse_language_file(const std::string& path,
                         std::vector<std::pair<std::string, std::string>>* strings,
                         std::string* name) {
    std::string text;
    if (!read_file(path, text)) return false;

    const char* p = text.c_str();
    skip_ws(p);
    if (*p != '{') return false;
    ++p;

    while (true) {
        skip_ws(p);
        if (*p == '}' || !*p) break;
        std::string key;
        if (!parse_string(p, key)) return false;
        skip_ws(p);
        if (*p != ':') return false;
        ++p;
        skip_ws(p);

        if (key == "strings" && strings && *p == '{') {
            ++p;
            while (true) {
                skip_ws(p);
                if (*p == '}' || !*p) break;
                std::string k, v;
                if (!parse_string(p, k)) return false;
                skip_ws(p);
                if (*p != ':') return false;
                ++p;
                skip_ws(p);
                if (!parse_string(p, v)) return false;
                strings->push_back(std::make_pair(k, v));
                skip_ws(p);
                if (*p == ',') ++p;
            }
            if (*p == '}') ++p;
        } else if (key == "name" && name && *p == '"') {
            if (!parse_string(p, *name)) return false;
        } else {
            skip_value(p);
        }

        skip_ws(p);
        if (*p == ',') ++p;
    }
    return true;
}

void load_language(int language) {
    g_strings.clear();
    if (language < 0 || language >= EMU_LANG_COUNT) return;
    resolve_dir();

    std::string path = g_dir + "/" + k_file_names[language];
    std::vector<std::pair<std::string, std::string>> strings;
    if (parse_language_file(path, &strings, nullptr)) g_strings.swap(strings);
}

} // namespace

void i18n_init(void) {
    resolve_dir();
    for (int i = 0; i < EMU_LANG_COUNT; i++) {
        std::string name;
        if (parse_language_file(g_dir + "/" + k_file_names[i], nullptr, &name) && !name.empty())
            g_names[i] = name;
        else
            g_names[i] = k_default_names[i];
    }
    load_language(g_language);
}

void i18n_set_language(int language) {
    if (language < 0 || language >= EMU_LANG_COUNT) language = EMU_LANG_ENGLISH;
    if (language == g_language && !g_strings.empty()) return;
    g_language = language;
    load_language(g_language);
}

int i18n_language(void) {
    return g_language;
}

int i18n_language_count(void) {
    return EMU_LANG_COUNT;
}

const char* i18n_language_name(int language) {
    if (language < 0 || language >= EMU_LANG_COUNT) language = EMU_LANG_ENGLISH;
    if (g_names[language].empty()) return k_default_names[language];
    return g_names[language].c_str();
}

const char* tr(const char* english) {
    if (!english || !english[0]) return english ? english : "";
    if (g_strings.empty()) return english;

    for (const auto& entry : g_strings) {
        if (entry.first == english) return entry.second.c_str();
    }
    return english;
}
