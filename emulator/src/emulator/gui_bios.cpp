// ------------------------------------------------------------------------------
//          gui_bios.cpp - BIOS browser panel
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------

#include "gui_internal.hpp"

// -----------------------------------------------------------------------------
// BIOS browser state (files under i80148/PC48/BIOS/<cpu-model>/*.bin).
// -----------------------------------------------------------------------------
struct BiosEntry {
    std::string path;
    std::string name;
    std::string model;  // first-level subdirectory, empty for the root folder
};

char g_bios_root[MAX_PATH] = "";
char g_selected_bios_path[EMU_CONFIG_PATH_MAX] = "";
char g_bios_status[192] = "";
bool g_bios_needs_scan = true;
bool g_bios_only_current = false;
int  g_bios_selected = -1;
std::vector<BiosEntry> g_bios_entries;

// -----------------------------------------------------------------------------
// BIOS browser
// -----------------------------------------------------------------------------

bool path_is_directory(const std::string& path) {
    DWORD attrs = GetFileAttributesA(path.c_str());
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY);
}

bool has_bin_extension(const std::string& name) {
    if (name.size() < 5) return false;
    std::string ext = name.substr(name.size() - 4);
    for (char& ch : ext) ch = (char)tolower((unsigned char)ch);
    return ext == ".bin";
}

std::string find_bios_root() {
    std::string exe_dir = emu_exe_dir();
    const char* candidates[] = {
        "bios",
        "roms"
    };

    for (const char* rel : candidates) {
        std::string path = exe_dir.empty() ? std::string(rel) : (exe_dir + "/" + rel);
        if (path_is_directory(path)) return path;
    }

    // Last resort: relative to the current working directory.
    if (path_is_directory(candidates[0])) return candidates[0];
    return "";
}

void scan_bios_recursive(const std::string& dir, const std::string& model,
                                std::vector<BiosEntry>& out) {
    std::string pattern = dir + "/*";
    WIN32_FIND_DATAA fd;
    HANDLE h = FindFirstFileA(pattern.c_str(), &fd);
    if (h == INVALID_HANDLE_VALUE) return;

    do {
        std::string name = fd.cFileName;
        if (name == "." || name == "..") continue;

        std::string full = dir + "/" + name;
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            scan_bios_recursive(full, model.empty() ? name : (model + "/" + name), out);
        } else if (has_bin_extension(name)) {
            BiosEntry entry;
            entry.path = full;
            entry.name = name;
            entry.model = model;
            out.push_back(entry);
        }
    } while (FindNextFileA(h, &fd));

    FindClose(h);
}

void rescan_bios_files() {
    std::string previous;
    if (g_bios_selected >= 0 && g_bios_selected < (int)g_bios_entries.size()) {
        previous = g_bios_entries[g_bios_selected].path;
    }

    g_bios_entries.clear();
    g_bios_selected = -1;

    std::string root = find_bios_root();
    if (!root.empty()) {
        root = normalize_path(root.c_str());
    }
    if (root.empty()) {
        g_bios_root[0] = '\0';
        snprintf(g_bios_status, sizeof(g_bios_status),
                 "BIOS folder not found. Expected i80148/PC48/BIOS next to the project.");
    } else {
        cfg_copy(g_bios_root, sizeof(g_bios_root), root.c_str());
        scan_bios_recursive(root, "", g_bios_entries);

        std::sort(g_bios_entries.begin(), g_bios_entries.end(),
                  [](const BiosEntry& a, const BiosEntry& b) {
                      int cmp = _stricmp(a.model.c_str(), b.model.c_str());
                      if (cmp != 0) return cmp < 0;
                      return _stricmp(a.name.c_str(), b.name.c_str()) < 0;
                  });

        // Keep the current CPU model group at the top for convenience.
        std::string current = g_current_backend ? g_current_backend->name : "";
        if (!current.empty()) {
            std::stable_sort(g_bios_entries.begin(), g_bios_entries.end(),
                             [&current](const BiosEntry& a, const BiosEntry& b) {
                                 bool a_current = _stricmp(a.model.c_str(), current.c_str()) == 0;
                                 bool b_current = _stricmp(b.model.c_str(), current.c_str()) == 0;
                                 return a_current && !b_current;
                             });
        }

        snprintf(g_bios_status, sizeof(g_bios_status), "Found %d BIOS image(s).",
                 (int)g_bios_entries.size());
    }

    // Restore the previous selection, or select the currently loaded file.
    for (int i = 0; i < (int)g_bios_entries.size(); i++) {
        bool matches_previous = !previous.empty() &&
                                _stricmp(g_bios_entries[i].path.c_str(), previous.c_str()) == 0;
        bool matches_loaded = previous.empty() && g_selected_bios_path[0] &&
                              paths_equal(g_bios_entries[i].path, g_selected_bios_path);
        if (matches_previous || matches_loaded) {
            g_bios_selected = i;
            break;
        }
    }

    fprintf(stderr, "[BIOS] %s\n", g_bios_status);
    g_bios_needs_scan = false;
}

bool load_bios_file(Cpu* cpu, std::vector<uint8_t>& memory,
                           std::vector<uint8_t>& vram, const char* path) {
    if (!cpu || !path || !path[0]) return false;

    FILE* f = fopen(path, "rb");
    if (!f) {
        snprintf(g_bios_status, sizeof(g_bios_status), "Cannot open BIOS file: %s", path);
        return false;
    }
    fclose(f);

    if (cpu->mem && cpu->mem_size > 0) {
        size_t low = cpu->mem_size < 0x00020000 ? cpu->mem_size : 0x00020000;
        memset(cpu->mem, 0, low);
    }

    emulator_reset_cpu(cpu, memory, vram);

    if (cpu_load_file(cpu, path, 0x00000000) != 0) {
        snprintf(g_bios_status, sizeof(g_bios_status), "Failed to load BIOS: %s", path);
        return false;
    }

    if (cpu->backend) {
        cpu_set_reg(cpu, cpu->backend->pc_register, 0x00000000);
    }
    g_cpu_running = true;
    emulator_set_bios_path(path);

    if (g_window) {
        char title[512];
        const char* name = strrchr(path, '\\');
        if (!name) name = strrchr(path, '/');
        name = name ? name + 1 : path;
        snprintf(title, sizeof(title), "%s - %s - BIOS: %s",
                 cpu->backend ? cpu->backend->name : "cpu",
                 g_vc ? g_vc->name : "no-vc", name);
        SDL_SetWindowTitle(g_window, title);
    }

    snprintf(g_bios_status, sizeof(g_bios_status), "Loaded BIOS: %s", path);
    return true;
}

void render_bios_tab(Cpu* cpu, std::vector<uint8_t>& memory,
                            std::vector<uint8_t>& vram) {
    if (g_bios_needs_scan) rescan_bios_files();

    ImGui::TextWrapped(tr("BIOS folder: %s"), g_bios_root[0] ? g_bios_root : tr("(not found)"));
    ImGui::TextWrapped(tr("Loaded: %s"), g_selected_bios_path[0] ? g_selected_bios_path : tr("(none)"));

    if (emu_button(tr("Rescan"), 90.0f)) {
        g_bios_needs_scan = true;
    }
    ImGui::SameLine();
    if (emu_button(tr("Load BIOS file..."), 150.0f)) {
        char path[MAX_PATH] = "";
        if (open_file_dialog(path, sizeof(path),
                "BIOS images (*.bin)\0*.bin\0All files (*.*)\0*.*\0",
                tr("Select BIOS image"))) {
            load_bios_file(cpu, memory, vram, path);
            g_bios_selected = -1;
            g_bios_needs_scan = true;
        }
    }
    ImGui::SameLine();
    ImGui::Checkbox(tr("Current CPU only"), &g_bios_only_current);

    if (g_bios_status[0]) {
        ImGui::TextColored(emu_success_color(), "%s", g_bios_status);
    }

    ImGui::Separator();

    const std::string current = g_current_backend ? g_current_backend->name : "";
    ImGui::BeginChild("BiosList", ImVec2(0, 250), true);
    if (g_bios_entries.empty()) {
        ImGui::TextDisabled("%s", tr("No .bin files found."));
        ImGui::TextDisabled("%s", tr("Expected layout: i80148/PC48/BIOS/<cpu-model>/*.bin"));
    } else {
        std::string last_group;
        bool group_open = false;
        bool any_visible = false;

        for (int i = 0; i < (int)g_bios_entries.size(); i++) {
            const BiosEntry& entry = g_bios_entries[i];
            if (g_bios_only_current && !current.empty() &&
                _stricmp(entry.model.c_str(), current.c_str()) != 0) {
                continue;
            }

            std::string group = entry.model.empty() ? "General" : entry.model;
            if (group != last_group) {
                if (group_open) ImGui::TreePop();
                bool is_current = !current.empty() &&
                                  _stricmp(entry.model.c_str(), current.c_str()) == 0;
                ImGuiTreeNodeFlags flags = ImGuiTreeNodeFlags_DefaultOpen;
                if (is_current) flags |= ImGuiTreeNodeFlags_Selected;
                ImGui::PushID(group.c_str());
                group_open = ImGui::TreeNodeEx(group.c_str(), flags, "%s", group.c_str());
                ImGui::PopID();
                last_group = group;
            }

            if (group_open) {
                ImGui::PushID(i);
                bool selected = (g_bios_selected == i);
                if (ImGui::Selectable(entry.name.c_str(), selected,
                                      ImGuiSelectableFlags_AllowDoubleClick)) {
                    g_bios_selected = i;
                    if (ImGui::IsMouseDoubleClicked(0)) {
                        load_bios_file(cpu, memory, vram, entry.path.c_str());
                    }
                }
                if (selected) ImGui::SetItemDefaultFocus();
                ImGui::PopID();
                any_visible = true;
            }
        }
        if (group_open) ImGui::TreePop();

        if (!any_visible) {
            ImGui::TextDisabled("%s", tr("No BIOS images for the current CPU model."));
        }
    }
    ImGui::EndChild();

    bool has_selection = g_bios_selected >= 0 &&
                         g_bios_selected < (int)g_bios_entries.size();
    if (!has_selection) ImGui::BeginDisabled();
    if (emu_button(tr("Load selected BIOS"), 180.0f)) {
        if (g_bios_selected >= 0 &&
            g_bios_selected < (int)g_bios_entries.size()) {
            load_bios_file(cpu, memory, vram,
                           g_bios_entries[g_bios_selected].path.c_str());
        }
    }
    if (!has_selection) ImGui::EndDisabled();
    ImGui::SameLine();
    if (emu_button(tr("Clear selection"), 130.0f)) {
        g_bios_selected = -1;
        has_selection = false;
    }
    if (g_bios_selected >= 0 &&
        g_bios_selected < (int)g_bios_entries.size()) {
        ImGui::TextWrapped(tr("Selected: %s"),
                           g_bios_entries[g_bios_selected].path.c_str());
    }
}

