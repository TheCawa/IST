// ------------------------------------------------------------------------------
//          gui_config.cpp - configuration file and native file dialogs
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------

#include "gui_internal.hpp"

std::wstring utf8_to_wide(const char* s) {
    if (!s || !s[0]) return std::wstring();
    int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, nullptr, 0);
    if (n <= 0) return std::wstring();
    std::wstring out((size_t)(n - 1), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s, -1, out.data(), n);
    return out;
}

std::string wide_to_utf8(const wchar_t* w) {
    if (!w || !w[0]) return std::string();
    int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr);
    if (n <= 0) return std::string();
    std::string out((size_t)(n - 1), '\0');
    WideCharToMultiByte(CP_UTF8, 0, w, -1, out.data(), n, nullptr, nullptr);
    return out;
}

std::wstring utf8_filter_to_wide(const char* filter) {
    if (!filter) return std::wstring();
    size_t len = 0;
    while (filter[len] || filter[len + 1]) len++;
    len += 2;  // двойной нулевой терминатор
    int n = MultiByteToWideChar(CP_UTF8, 0, filter, (int)len, nullptr, 0);
    if (n <= 0) return std::wstring();
    std::wstring out((size_t)n, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, filter, (int)len, out.data(), n);
    return out;
}

// Native Windows file-open dialog
bool open_file_dialog(char* out_path, size_t max_len, const char* filter, const char* title) {
    wchar_t filename[MAX_PATH] = L"";
    std::wstring wfilter = utf8_filter_to_wide(filter);
    std::wstring wtitle  = utf8_to_wide(title);
    OPENFILENAMEW ofn;
    ZeroMemory(&ofn, sizeof(ofn));
    ofn.lStructSize = sizeof(ofn);
    ofn.hwndOwner   = nullptr;
    ofn.lpstrFile   = filename;
    ofn.nMaxFile    = MAX_PATH;
    ofn.lpstrFilter = wfilter.c_str();
    ofn.nFilterIndex = 1;
    ofn.lpstrTitle  = wtitle.c_str();
    ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
    if (!GetOpenFileNameW(&ofn)) return false;
    std::string utf8 = wide_to_utf8(filename);
    strncpy(out_path, utf8.c_str(), max_len - 1);
    out_path[max_len - 1] = '\0';
    return true;
}

bool save_file_dialog(char* out_path, size_t max_len, const char* filter,
                             const char* title, const char* def_ext) {
    wchar_t filename[MAX_PATH] = L"";
    std::wstring wfilter = utf8_filter_to_wide(filter);
    std::wstring wtitle  = utf8_to_wide(title);
    std::wstring wext    = def_ext ? utf8_to_wide(def_ext) : std::wstring();
    OPENFILENAMEW ofn;
    ZeroMemory(&ofn, sizeof(ofn));
    ofn.lStructSize = sizeof(ofn);
    ofn.hwndOwner   = nullptr;
    ofn.lpstrFile   = filename;
    ofn.nMaxFile    = MAX_PATH;
    ofn.lpstrFilter = wfilter.c_str();
    ofn.nFilterIndex = 1;
    ofn.lpstrTitle  = wtitle.c_str();
    ofn.lpstrDefExt = wext.empty() ? nullptr : wext.c_str();
    ofn.Flags = OFN_OVERWRITEPROMPT | OFN_NOCHANGEDIR;
    if (!GetSaveFileNameW(&ofn)) return false;
    std::string utf8 = wide_to_utf8(filename);
    strncpy(out_path, utf8.c_str(), max_len - 1);
    out_path[max_len - 1] = '\0';
    return true;
}

// -----------------------------------------------------------------------------
// Persistent configuration
// -----------------------------------------------------------------------------

std::string emu_exe_dir() {
    char buf[MAX_PATH];
    DWORD len = GetModuleFileNameA(nullptr, buf, MAX_PATH);
    if (len == 0 || len >= MAX_PATH) return "";
    for (int i = (int)len - 1; i >= 0; i--) {
        if (buf[i] == '\\' || buf[i] == '/') {
            buf[i] = '\0';
            break;
        }
    }
    return std::string(buf);
}

const char* emulator_config_file_path() {
    static std::string path;
    if (path.empty()) {
        std::string dir = emu_exe_dir();
        path = dir.empty() ? std::string("emulator.cfg") : (dir + "/emulator.cfg");
    }
    return path.c_str();
}

void cfg_copy(char* dst, size_t dst_size, const char* src) {
    if (!dst || dst_size == 0) return;
    if (!src) src = "";
    snprintf(dst, dst_size, "%s", src);
}

void cfg_trim(char* s) {
    if (!s) return;
    char* start = s;
    while (*start == ' ' || *start == '\t') start++;
    if (start != s) memmove(s, start, strlen(start) + 1);
    size_t len = strlen(s);
    while (len > 0) {
        char c = s[len - 1];
        if (c != ' ' && c != '\t' && c != '\r' && c != '\n') break;
        s[--len] = '\0';
    }
}

// Canonical absolute path with Windows separators, used to compare paths that
// may be written differently ("../dir/file" vs "dir/file", '/' vs '\\').
std::string normalize_path(const char* path) {
    if (!path || !path[0]) return "";
    char buf[MAX_PATH * 2];
    DWORD len = GetFullPathNameA(path, sizeof(buf), buf, nullptr);
    std::string out = (len > 0 && len < sizeof(buf)) ? std::string(buf) : std::string(path);
    for (char& c : out) {
        if (c == '/') c = '\\';
    }
    return out;
}

bool paths_equal(const std::string& a, const char* b) {
    return _stricmp(normalize_path(a.c_str()).c_str(),
                    normalize_path(b).c_str()) == 0;
}

void emulator_config_defaults(EmulatorConfig* cfg) {
    if (!cfg) return;
    memset(cfg, 0, sizeof(*cfg));
    cfg_copy(cfg->cpu, sizeof(cfg->cpu), "i80148");
    cfg->display_width = 640;
    cfg->display_height = 400;
    cfg->display_scale = 1.0f;
    cfg->aspect_43 = 0;
    cfg->bilinear = 0;
    cfg->color_depth = 8;
    cfg->theme = EMU_THEME_LIGHT;
    cfg->discord_rpc = 1;
    cfg->language = 0;
    cfg->check_updates = 0;
    cfg->speed_mode = CPU_SPEED_ADAPTIVE;
    cfg->fixed_steps = 50;
    cfg->max_steps = 100000;
    cfg->frame_budget_ms = 10;
    cfg->disk_drive = 0;
    cfg->psg_volume = 100;
    cfg->valid = false;
}

bool emulator_config_load(EmulatorConfig* cfg) {
    if (!cfg) return false;
    emulator_config_defaults(cfg);

    FILE* f = fopen(emulator_config_file_path(), "r");
    if (!f) return false;

    char line[1024];
    bool any = false;
    while (fgets(line, sizeof(line), f)) {
        cfg_trim(line);
        if (!line[0] || line[0] == '#' || line[0] == ';') continue;

        char* eq = strchr(line, '=');
        if (!eq) continue;
        *eq = '\0';
        char* key = line;
        char* val = eq + 1;
        cfg_trim(key);
        cfg_trim(val);
        if (!key[0]) continue;

        if (strcmp(key, "cpu") == 0) {
            cfg_copy(cfg->cpu, sizeof(cfg->cpu), val);
        } else if (strcmp(key, "video_card") == 0) {
            cfg_copy(cfg->video_card, sizeof(cfg->video_card), val);
        } else if (strcmp(key, "bios") == 0) {
            cfg_copy(cfg->bios_path, sizeof(cfg->bios_path), val);
        } else if (strncmp(key, "disk", 4) == 0 &&
                   key[4] >= '0' && key[4] <= '9' && key[5] == '\0') {
            int idx = key[4] - '0';
            if (idx >= 0 && idx < DISK_MAX_DRIVES) {
                cfg_copy(cfg->disk_paths[idx], sizeof(cfg->disk_paths[idx]), val);
            }
        } else if (strcmp(key, "ram_kb") == 0) {
            cfg->ram_kb = atoi(val);
        } else if (strcmp(key, "vram_kb") == 0) {
            cfg->vram_kb = atoi(val);
        } else if (strcmp(key, "display_width") == 0) {
            cfg->display_width = atoi(val);
        } else if (strcmp(key, "display_height") == 0) {
            cfg->display_height = atoi(val);
        } else if (strcmp(key, "display_scale") == 0) {
            cfg->display_scale = (float)atof(val);
        } else if (strcmp(key, "aspect_43") == 0) {
            cfg->aspect_43 = atoi(val);
        } else if (strcmp(key, "bilinear") == 0) {
            cfg->bilinear = atoi(val);
        } else if (strcmp(key, "color_depth") == 0) {
            cfg->color_depth = atoi(val);
        } else if (strcmp(key, "theme") == 0) {
            cfg->theme = atoi(val);
        } else if (strcmp(key, "discord_rpc") == 0) {
            cfg->discord_rpc = atoi(val) ? 1 : 0;
        } else if (strcmp(key, "language") == 0) {
            cfg->language = atoi(val);
        } else if (strcmp(key, "check_updates") == 0) {
            cfg->check_updates = atoi(val) ? 1 : 0;
        } else if (strcmp(key, "speed_mode") == 0) {
            cfg->speed_mode = atoi(val);
        } else if (strcmp(key, "fixed_steps") == 0) {
            cfg->fixed_steps = atoi(val);
        } else if (strcmp(key, "max_steps") == 0) {
            cfg->max_steps = atoi(val);
        } else if (strcmp(key, "frame_budget_ms") == 0) {
            cfg->frame_budget_ms = atoi(val);
        } else if (strcmp(key, "disk_drive") == 0) {
            cfg->disk_drive = atoi(val);
        } else if (strcmp(key, "psg_volume") == 0) {
            cfg->psg_volume = atoi(val);
        } else {
            continue;
        }
        any = true;
    }
    fclose(f);

    cfg->valid = any;
    return any;
}

bool emulator_config_save(const EmulatorConfig* cfg) {
    if (!cfg) return false;
    FILE* f = fopen(emulator_config_file_path(), "w");
    if (!f) return false;

    fprintf(f, "# IST emulator configuration\n");
    fprintf(f, "# Automatically written on exit. Command-line options override these values.\n\n");
    fprintf(f, "cpu=%s\n", cfg->cpu);
    fprintf(f, "video_card=%s\n", cfg->video_card);
    fprintf(f, "bios=%s\n", cfg->bios_path);
    for (int i = 0; i < DISK_MAX_DRIVES; i++) {
        fprintf(f, "disk%d=%s\n", i, cfg->disk_paths[i]);
    }
    fprintf(f, "ram_kb=%d\n", cfg->ram_kb);
    fprintf(f, "vram_kb=%d\n", cfg->vram_kb);
    fprintf(f, "display_width=%d\n", cfg->display_width);
    fprintf(f, "display_height=%d\n", cfg->display_height);
    fprintf(f, "display_scale=%.3f\n", cfg->display_scale);
    fprintf(f, "aspect_43=%d\n", cfg->aspect_43 ? 1 : 0);
    fprintf(f, "bilinear=%d\n", cfg->bilinear ? 1 : 0);
    fprintf(f, "color_depth=%d\n", cfg->color_depth);
    fprintf(f, "theme=%d\n", cfg->theme);
    fprintf(f, "discord_rpc=%d\n", cfg->discord_rpc ? 1 : 0);
    fprintf(f, "language=%d\n", cfg->language);
    fprintf(f, "check_updates=%d\n", cfg->check_updates ? 1 : 0);
    fprintf(f, "speed_mode=%d\n", cfg->speed_mode);
    fprintf(f, "fixed_steps=%d\n", cfg->fixed_steps);
    fprintf(f, "max_steps=%d\n", cfg->max_steps);
    fprintf(f, "frame_budget_ms=%d\n", cfg->frame_budget_ms);
    fprintf(f, "disk_drive=%d\n", cfg->disk_drive);
    fprintf(f, "psg_volume=%d\n", cfg->psg_volume);

    fclose(f);
    return true;
}

void emulator_apply_config(const EmulatorConfig* cfg) {
    if (!cfg) return;

    if (cfg->display_width >= 160 && cfg->display_width <= 4096)
        g_display_width = cfg->display_width;
    if (cfg->display_height >= 100 && cfg->display_height <= 4096)
        g_display_height = cfg->display_height;

    float scale = cfg->display_scale;
    if (scale < 0.5f) scale = 0.5f;
    if (scale > 3.0f) scale = 3.0f;
    if (scale > 0.0f) g_display_scale = scale;

    g_display_4_3 = (cfg->aspect_43 != 0);
    g_bilinear = (cfg->bilinear != 0);

    if (cfg->color_depth == 4) g_color_depth = 16;
    else if (cfg->color_depth == 16) g_color_depth = 65536;
    else g_color_depth = 256;
    g_theme = (cfg->theme == EMU_THEME_DARK) ? EMU_THEME_DARK : EMU_THEME_LIGHT;

    g_discord_enabled = (cfg->discord_rpc != 0);
    g_language = cfg->language;
    if (g_language < 0 || g_language >= EMU_LANG_COUNT) g_language = EMU_LANG_ENGLISH;
    i18n_set_language(g_language);
    g_font_reload = true;
    g_check_updates = (cfg->check_updates != 0);

    int speed = cfg->speed_mode;
    if (speed < CPU_SPEED_ADAPTIVE) speed = CPU_SPEED_ADAPTIVE;
    if (speed > CPU_SPEED_UNLIMITED) speed = CPU_SPEED_UNLIMITED;
    g_cpu_speed_mode = (CpuSpeedMode)speed;

    if (cfg->fixed_steps > 0) g_cpu_fixed_steps = cfg->fixed_steps;
    if (cfg->max_steps > 0) g_cpu_max_steps = cfg->max_steps;
    if (cfg->frame_budget_ms > 0) {
        g_cpu_budget_ms = cfg->frame_budget_ms;
        if (g_cpu_budget_ms > 15) g_cpu_budget_ms = 15;
    }
    if (cfg->disk_drive >= 0 && cfg->disk_drive < DISK_MAX_DRIVES)
        g_disk_drive_idx = cfg->disk_drive;

    g_psg_volume = (cfg->psg_volume < 0) ? 0 : (cfg->psg_volume > 100 ? 100 : cfg->psg_volume);
    psg_set_master_volume(g_psg_volume / 100.0f);
}

void emulator_capture_config(EmulatorConfig* cfg, const Cpu* cpu) {
    if (!cfg) return;
    memset(cfg, 0, sizeof(*cfg));

    cfg_copy(cfg->cpu, sizeof(cfg->cpu),
             (cpu && cpu->backend) ? cpu->backend->name : "i80148");
    cfg_copy(cfg->video_card, sizeof(cfg->video_card), g_vc ? g_vc->name : "");
    cfg_copy(cfg->bios_path, sizeof(cfg->bios_path), g_selected_bios_path);

    if (cpu) {
        for (int i = 0; i < DISK_MAX_DRIVES; i++) {
            cfg_copy(cfg->disk_paths[i], sizeof(cfg->disk_paths[i]),
                     cpu->disk_drives[i].image_path);
        }
    }

    cfg->ram_kb = (int)g_desired_ram_kb;
    cfg->vram_kb = (int)g_desired_vram_kb;
    cfg->display_width = g_display_width;
    cfg->display_height = g_display_height;
    cfg->display_scale = g_display_scale;
    cfg->aspect_43 = g_display_4_3 ? 1 : 0;
    cfg->bilinear = g_bilinear ? 1 : 0;
    cfg->color_depth = (g_color_depth == 16) ? 4 : (g_color_depth == 65536 ? 16 : 8);
    cfg->theme = g_theme;
    cfg->discord_rpc = g_discord_enabled ? 1 : 0;
    cfg->language = g_language;
    cfg->check_updates = g_check_updates ? 1 : 0;
    cfg->speed_mode = (int)g_cpu_speed_mode;
    cfg->fixed_steps = g_cpu_fixed_steps;
    cfg->max_steps = g_cpu_max_steps;
    cfg->frame_budget_ms = g_cpu_budget_ms;
    cfg->disk_drive = g_disk_drive_idx;
    cfg->psg_volume = g_psg_volume;
    cfg->valid = true;
}

bool emulator_save_current_config(const Cpu* cpu) {
    EmulatorConfig cfg;
    emulator_capture_config(&cfg, cpu);
    bool ok = emulator_config_save(&cfg);
    if (!ok) {
        fprintf(stderr, "[WARN] Failed to save configuration to %s\n",
                emulator_config_file_path());
    }
    return ok;
}

void emulator_set_bios_path(const char* path) {
    std::string normalized = normalize_path(path ? path : "");
    cfg_copy(g_selected_bios_path, sizeof(g_selected_bios_path), normalized.c_str());
}
