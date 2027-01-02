// ------------------------------------------------------------------------------
//          gui_emulator.cpp - GUI emulator rendering and controls
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  This program is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program. If not, see <https://gnu.org>.
// ------------------------------------------------------------------------------

#include "gui_internal.hpp"

void emulator_render(Cpu* cpu, SDL_Renderer* renderer, std::vector<uint8_t>& memory, std::vector<uint8_t>& vram) {
    g_lr_cpu = cpu;
    g_lr_renderer = renderer;
    g_lr_mem = &memory;
    g_lr_vram = &vram;
    g_rendering = true;
    {
        uint32_t now = (uint32_t)SDL_GetTicks();
        if (g_video_last_tick == 0) g_video_last_tick = now;
        if (g_cpu_running) g_video_time_ms += (now - g_video_last_tick);
        g_video_last_tick = now;
    }
    (void)vram;  // available for future VRAM viewers
    if (cpu && cpu->backend && !g_current_backend) {
        g_current_backend = cpu->backend;
    }
    if (g_bios_needs_scan) {
        rescan_bios_files();
    }

    if (g_vc) {
        g_vc->update(cpu);
    }

    SDL_Texture* screen_tex = g_vc ? g_vc->get_texture() : nullptr;

    #if SDL_VERSION_ATLEAST(2, 0, 12)
    if (screen_tex) {
        SDL_SetTextureScaleMode(
            screen_tex,
            g_bilinear ? SDL_ScaleModeLinear : SDL_ScaleModeNearest
        );
    }
    #endif
    int display_w = (int)(g_display_width * g_display_scale);
    int display_h = (int)(g_display_height * g_display_scale);

    if (g_font_reload) {
        g_font_reload = false;
        emu_rebuild_ui_font();
    }

    // Background update check: join the worker and notify on a new result.
    updater_poll();
    if (updater_consume_new_result()) {
        UpdateStatus update = updater_status();
        if (update == UpdateStatus::Available || update == UpdateStatus::Ready) {
            g_open_updates = true;
        }
    }

    ImGui_ImplSDLRenderer2_NewFrame();
    ImGui_ImplSDL2_NewFrame();
    ImGui::NewFrame();

    // Screenshot hotkeys (issue #15): F12 copies, Ctrl+F12 saves.
    if (!ImGui::GetIO().WantTextInput && ImGui::IsKeyPressed(ImGuiKey_F12, false)) {
        if (ImGui::GetIO().KeyCtrl) emu_screenshot_save();
        else emu_screenshot_copy();
    }

    if (g_scale_mode) {
        ImGuiIO& io = ImGui::GetIO();
        ImGui::SetNextWindowPos(ImVec2(0, 0));
        ImGui::SetNextWindowSize(io.DisplaySize);
        ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding, ImVec2(0, 0));
        ImGui::PushStyleVar(ImGuiStyleVar_WindowBorderSize, 0.0f);
        ImGui::PushStyleColor(ImGuiCol_WindowBg, ImVec4(0, 0, 0, 1));
        ImGui::Begin("ScaleWindow", nullptr,
                     ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove |
                     ImGuiWindowFlags_NoBringToFrontOnFocus | ImGuiWindowFlags_NoSavedSettings |
                     ImGuiWindowFlags_NoScrollbar | ImGuiWindowFlags_NoScrollWithMouse);

        if (screen_tex) {
            ImVec2 area = ImGui::GetContentRegionAvail();
            ImVec2 image_size = emu_screen_size(area.x, area.y);
            if (image_size.x > 0.0f && image_size.y > 0.0f) {
                ImVec2 pos = ImGui::GetCursorPos();
                ImGui::SetCursorPos(ImVec2(pos.x + (area.x - image_size.x) * 0.5f,
                                           pos.y + (area.y - image_size.y) * 0.5f));
                ImGui::Image((ImTextureID)(intptr_t)screen_tex, image_size);
                emu_record_screen_rect(renderer, ImGui::GetItemRectMin(), ImGui::GetItemRectMax());
                if (!g_input_captured && ImGui::IsItemHovered() && ImGui::IsMouseClicked(0))
                    emulator_capture_input();
            }
        }

        ImGui::End();
        ImGui::PopStyleColor();
        ImGui::PopStyleVar(2);

        emu_render_toast();
        ImGui::Render();
        SDL_SetRenderDrawColor(renderer, 0, 0, 0, 255);
        SDL_RenderClear(renderer);
        ImGui_ImplSDLRenderer2_RenderDrawData(ImGui::GetDrawData(), renderer);
        emu_process_screenshot(renderer);
        SDL_RenderPresent(renderer);
        return;
    }

    emu_render_titlebar();

    // Custom menu bar, placed below the title bar (issue #26).
    ImGui::SetNextWindowPos(ImVec2(0.0f, EMU_TITLEBAR_HEIGHT));
    ImGui::SetNextWindowSize(ImVec2(ImGui::GetIO().DisplaySize.x, ImGui::GetFrameHeight()));
    ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding, ImVec2(0.0f, 0.0f));
    ImGui::Begin("##MenuBarWindow", nullptr,
                 ImGuiWindowFlags_MenuBar | ImGuiWindowFlags_NoDecoration |
                 ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoSavedSettings |
                 ImGuiWindowFlags_NoBringToFrontOnFocus | ImGuiWindowFlags_NoScrollbar |
                 ImGuiWindowFlags_NoScrollWithMouse);
    // Restore the padding before the menus: popups read the style when they are
    // submitted, and zero padding made them look clipped.
    ImGui::PopStyleVar();
    if (ImGui::BeginMenuBar()) {
        if (ImGui::BeginMenu(tr("FILE"))) {
            if (ImGui::MenuItem(tr("Open ROM..."))) {
                if (open_file_dialog(g_rom_path, sizeof(g_rom_path),
                        "i80148 binaries (*.bin;*.hex)\0*.bin;*.hex\0All files (*.*)\0*.*\0",
                        tr("Open ROM / Program"))) {
                    g_load_error[0] = '\0';
                    g_open_load_popup = true;
                }
            }
            if (ImGui::MenuItem(tr("Open Disk Image..."))) {
                if (open_file_dialog(g_disk_path, sizeof(g_disk_path),
                        "Disk images (*.bin;*.hex;*.img)\0*.bin;*.hex;*.img\0All files (*.*)\0*.*\0",
                        tr("Open Disk Image"))) {
                    if (g_disk_drive_idx >= 0 && g_disk_drive_idx < DISK_MAX_DRIVES) {
                        strncpy(cpu->disk_drives[g_disk_drive_idx].image_path, g_disk_path,
                                sizeof(cpu->disk_drives[g_disk_drive_idx].image_path) - 1);
                        cpu->disk_drives[g_disk_drive_idx].image_path[
                            sizeof(cpu->disk_drives[g_disk_drive_idx].image_path) - 1] = '\0';
                    }
                }
            }
            ImGui::Separator();
            if (ImGui::MenuItem(tr("Save state..."))) {
                char path[MAX_PATH] = "";
                if (save_file_dialog(path, sizeof(path),
                        "IST state (*.ips)\0*.ips\0All files (*.*)\0*.*\0",
                        tr("Save machine state"), "ips")) {
                    if (!save_machine_state(cpu, path)) {
                        emulator_show_error(tr("Failed to save state to %s"), path);
                    }
                }
            }
            if (ImGui::MenuItem(tr("Load state..."))) {
                char path[MAX_PATH] = "";
                if (open_file_dialog(path, sizeof(path),
                        "IST state (*.ips)\0*.ips\0All files (*.*)\0*.*\0",
                        tr("Load machine state"))) {
                    if (!load_machine_state(cpu, path, memory)) {
                        emulator_show_error(tr("Failed to load state from %s"), path);
                    }
                }
            }
            ImGui::Separator();
            if (ImGui::MenuItem(tr("Reset CPU"))) { emulator_reset_cpu(cpu, memory, vram); g_cpu_running = true; }
            if (ImGui::MenuItem(tr("Exit"))) {
                emulator_save_current_config(cpu);
                emulator_shutdown();
                exit(0);
            }
            ImGui::EndMenu();
        }

        if (ImGui::BeginMenu(tr("SYSTEM"))) {
            if (ImGui::BeginCombo("CPU", g_current_backend ? g_current_backend->name : tr("select"))) {
                extern const CpuBackend* cpu_backend_at(int idx);
                extern int cpu_backend_count(void);
                for (int i = 0; i < cpu_backend_count(); i++) {
                    const CpuBackend* b = cpu_backend_at(i);
                    if (!b) continue;
                    bool selected = (b == g_current_backend);
                    if (ImGui::Selectable(b->name, selected)) {
                        emulator_switch_cpu(cpu, b, memory, vram);
                    }
                    if (selected) ImGui::SetItemDefaultFocus();
                }
                ImGui::EndCombo();
            }
            char drive_label[64];
            const char* drive_name = cpu->disk_drives[g_disk_drive_idx].image_path[0]
                ? strrchr(cpu->disk_drives[g_disk_drive_idx].image_path, '\\')
                : nullptr;
            if (!drive_name) drive_name = cpu->disk_drives[g_disk_drive_idx].image_path[0]
                ? strrchr(cpu->disk_drives[g_disk_drive_idx].image_path, '/')
                : nullptr;
            if (drive_name) drive_name++; else drive_name = tr("(empty)");
            snprintf(drive_label, sizeof(drive_label), tr("Drive %d: %s"), g_disk_drive_idx, drive_name);
            if (ImGui::BeginCombo(tr("Disk drive"), drive_label)) {
                for (int i = 0; i < DISK_MAX_DRIVES; i++) {
                    const char* name = cpu->disk_drives[i].image_path[0]
                        ? strrchr(cpu->disk_drives[i].image_path, '\\')
                        : nullptr;
                    if (!name) name = cpu->disk_drives[i].image_path[0]
                        ? strrchr(cpu->disk_drives[i].image_path, '/')
                        : nullptr;
                    if (name) name++; else name = tr("(empty)");
                    char label[64];
                    snprintf(label, sizeof(label), tr("Drive %d: %s"), i, name);
                    bool selected = (i == g_disk_drive_idx);
                    if (ImGui::Selectable(label, selected)) {
                        g_disk_drive_idx = i;
                    }
                    if (selected) ImGui::SetItemDefaultFocus();
                }
                ImGui::EndCombo();
            }
            ImGui::SameLine();
            if (ImGui::Button(tr("Eject"))) {
                disk_drive_free_image(&cpu->disk_drives[g_disk_drive_idx]);
                cpu->disk_drives[g_disk_drive_idx].image_path[0] = '\0';
            }
            ImGui::SameLine();
            if (ImGui::Button(tr("Clear RAM"))) {
                uint32_t ram_start = cpu->backend ? cpu->backend->user_ram_start : 0x00060000;
                if (ram_start < cpu->mem_size) {
                    memset(&cpu->mem[ram_start], 0, cpu->mem_size - ram_start);
                }
                cpu->screen_dirty = true;
                if (g_vc && g_vc->reset) {
                    g_vc->reset(cpu);
                }
            }

            // RAM / VRAM size editors. Sizes are applied on Reset CPU.
            // The same 4 GB limit as on the command line applies here.
            const int max_mem_kb = (int)(CPU_MAX_MEM_SIZE / 1024);
            static bool ram_limit_warned = false;
            static bool vram_limit_warned = false;
            int ram_kb_editor = (int)(g_desired_ram_kb ? g_desired_ram_kb : (cpu->backend ? cpu->backend->mem_size_default / 1024 : 16 * 1024));
            int vram_kb_editor = (int)(g_desired_vram_kb ? g_desired_vram_kb : (cpu->backend ? cpu->backend->vram_size_default / 1024 : 512));
            ImGui::SetNextItemWidth(120.0f);
            if (ImGui::InputInt(tr("RAM (KB)"), &ram_kb_editor, 64, 1024)) {
                if (ram_kb_editor < 64) ram_kb_editor = 64;
                if (ram_kb_editor > max_mem_kb) {
                    ram_kb_editor = max_mem_kb;
                    if (!ram_limit_warned) {
                        ram_limit_warned = true;
                        emulator_show_error(tr("RAM limit is 4 GB (%d KB)."), max_mem_kb);
                    }
                } else if (ram_kb_editor < max_mem_kb) {
                    ram_limit_warned = false;
                }
                g_desired_ram_kb = (size_t)ram_kb_editor;
            }
            ImGui::SetNextItemWidth(120.0f);
            if (ImGui::InputInt(tr("VRAM (KB)"), &vram_kb_editor, 64, 1024)) {
                if (vram_kb_editor < 64) vram_kb_editor = 64;
                if (vram_kb_editor > max_mem_kb) {
                    vram_kb_editor = max_mem_kb;
                    if (!vram_limit_warned) {
                        vram_limit_warned = true;
                        emulator_show_error(tr("VRAM limit is 4 GB (%d KB)."), max_mem_kb);
                    }
                } else if (vram_kb_editor < max_mem_kb) {
                    vram_limit_warned = false;
                }
                g_desired_vram_kb = (size_t)vram_kb_editor;
            }
            ImGui::TextDisabled("%s", tr("Applied on Reset CPU. Limit: 4 GB."));

            ImGui::Separator();

            const char* speed_names[] = {tr("Adaptive"), tr("Fixed"), tr("Unlimited")};
            if (ImGui::BeginCombo(tr("CPU speed"), speed_names[g_cpu_speed_mode])) {
                for (int i = 0; i < 3; i++) {
                    bool selected = (i == (int)g_cpu_speed_mode);
                    if (ImGui::Selectable(speed_names[i], selected)) {
                        g_cpu_speed_mode = (CpuSpeedMode)i;
                    }
                    if (selected) ImGui::SetItemDefaultFocus();
                }
                ImGui::EndCombo();
            }

            if (g_cpu_speed_mode == CPU_SPEED_FIXED) {
                ImGui::SetNextItemWidth(120.0f);
                ImGui::InputInt(tr("Steps/frame"), &g_cpu_fixed_steps, 1, 100);
                if (g_cpu_fixed_steps < 1) g_cpu_fixed_steps = 1;
            }

            ImGui::SetNextItemWidth(120.0f);
            ImGui::InputInt(tr("Max steps/frame"), &g_cpu_max_steps, 100, 1000);
            if (g_cpu_max_steps < 1) g_cpu_max_steps = 1;

            ImGui::SetNextItemWidth(120.0f);
            ImGui::InputInt(tr("Frame budget (ms)"), &g_cpu_budget_ms, 1, 2);
            if (g_cpu_budget_ms < 1) g_cpu_budget_ms = 1;
            if (g_cpu_budget_ms > 15) g_cpu_budget_ms = 15;

            ImGui::Separator();
            ImGui::TextUnformatted(tr("Audio (PSG)"));
            ImGui::SetNextItemWidth(160.0f);
            if (ImGui::SliderInt(tr("PSG volume"), &g_psg_volume, 0, 100, "%d%%")) {
                psg_set_master_volume(g_psg_volume / 100.0f);
            }

            ImGui::EndMenu();
        }

        if (ImGui::BeginMenu(tr("GRAPHICS"))) {
            if (ImGui::BeginCombo(tr("Video card"), g_vc ? g_vc->name : tr("select"))) {
                for (int i = 0; g_video_cards[i]; i++) {
                    const VideoCard* vc = g_video_cards[i];
                    bool selected = (vc == g_vc);
                    if (ImGui::Selectable(vc->name, selected)) {
                        emulator_switch_vc(cpu, vc, renderer);
                    }
                    if (selected) ImGui::SetItemDefaultFocus();
                }
                ImGui::EndCombo();
            }

            // Display settings: host window size and color depth.
            // VC_MODE (0x2001A) remains under program control.
            struct { const char* name; int w; int h; } resolutions[] = {
                { "640x400",  640,  400 },
                { "800x600",  800,  600 },
                { "1024x768", 1024, 768 },
                { "1280x720", 1280, 720 },
            };
            const char* current_res_name = resolutions[0].name;
            for (int i = 0; i < (int)(sizeof(resolutions)/sizeof(resolutions[0])); i++) {
                if (resolutions[i].w == g_display_width && resolutions[i].h == g_display_height) {
                    current_res_name = resolutions[i].name;
                    break;
                }
            }
            if (ImGui::BeginCombo(tr("Display resolution"), current_res_name)) {
                for (int i = 0; i < (int)(sizeof(resolutions)/sizeof(resolutions[0])); i++) {
                    bool selected = (resolutions[i].w == g_display_width && resolutions[i].h == g_display_height);
                    if (ImGui::Selectable(resolutions[i].name, selected)) {
                        g_display_width = resolutions[i].w;
                        g_display_height = resolutions[i].h;
                        if (g_window) {
                            Uint32 wf = SDL_GetWindowFlags(g_window);
                            if (!(wf & (SDL_WINDOW_MAXIMIZED | SDL_WINDOW_FULLSCREEN))) {
                                SDL_SetWindowSize(g_window, g_display_width + 400, g_display_height + 80);
                            }
                        }
                    }
                    if (selected) ImGui::SetItemDefaultFocus();
                }
                ImGui::EndCombo();
            }

            // 65536 colors (16 bpp, RGB565) are available on the SCVA only.
            const char* depth_names[] = { tr("16 colors (4 bpp)"),
                                          tr("256 colors (8 bpp)"),
                                          tr("65536 colors (16 bpp, RGB565)") };
            const int depth_values[] = { 16, 256, 65536 };
            const bool scva = (g_vc == &g_videocard_scva);
            const int depth_count = scva ? 3 : 2;
            int depth_idx = (g_color_depth == 16) ? 0
                          : (g_color_depth == 65536 ? 2 : 1);
            if (depth_idx >= depth_count) depth_idx = depth_count - 1;
            if (ImGui::BeginCombo(tr("Color depth"), depth_names[depth_idx])) {
                for (int i = 0; i < depth_count; i++) {
                    bool selected = (i == depth_idx);
                    if (ImGui::Selectable(depth_names[i], selected)) {
                        g_color_depth = depth_values[i];
                        if (g_vc && g_vc->set_color_depth) {
                            g_vc->set_color_depth(g_color_depth);
                        }
                    }
                    if (selected) ImGui::SetItemDefaultFocus();
                }
                ImGui::EndCombo();
            }
            ImGui::TextDisabled("%s", tr("The mode set by the program decides the real depth."));

            ImGui::Separator();

            ImGui::Checkbox(tr("4:3 aspect ratio"), &g_display_4_3);
            ImGui::Checkbox(tr("Bilinear filtering"), &g_bilinear);
            bool stretch = g_scale_mode;
            if (ImGui::Checkbox(tr("Fullscreen (Ctrl+Alt+F)"), &stretch))
                emu_set_scale_mode(stretch);

            ImGui::EndMenu();
        }

        if (ImGui::BeginMenu(tr("HELP"))) {
            if (ImGui::MenuItem(tr("Preferences..."))) {
                g_open_settings = true;
            }
            ImGui::Separator();
            if (ImGui::MenuItem(tr("Check for updates..."))) {
                g_open_updates = true;
                updater_check_async();
            }
            ImGui::Separator();
            if (ImGui::MenuItem(tr("About"))) {
                g_open_about_popup = true;
            }
            ImGui::EndMenu();
        }

        ImGui::EndMenuBar();
    }
    ImGui::End();

    // --- About modal (HELP > About) ---
    if (g_open_about_popup) {
        ImGui::OpenPopup(tr("About IST Emulator"));
        g_open_about_popup = false;
    }
    if (ImGui::BeginPopupModal(tr("About IST Emulator"), nullptr, ImGuiWindowFlags_AlwaysAutoResize)) {
        if (g_logo_tex) {
            ImGui::Image((ImTextureID)(intptr_t)g_logo_tex, ImVec2(64, 64));
            ImGui::SameLine();
        }

        ImGui::BeginGroup();
        ImGui::TextUnformatted(tr("IST Emulator"));
        ImGui::Text(tr("Version %s"), IST_VERSION);
        ImGui::TextDisabled("%s", tr("Emulator of the IST virtual computer"));
        ImGui::EndGroup();

        ImGui::Spacing();
        ImGui::TextWrapped("%s", tr("Runs programs for the IST processors with the PC48 "
                                    "peripherals: video, disk, timer, RTC, keyboard, mouse, FPU, PSG and RNG."));
        ImGui::Separator();
        ImGui::Text("Copyright (C) 2026 TheCawa <vos80584@gmail.com>");
        ImGui::TextUnformatted(tr("License: GNU General Public License v3.0 (GPL-3.0)"));
        ImGui::Spacing();

        if (emu_button(tr("Source code"), 120.0f)) {
            emu_open_url("https://github.com/TheCawa/IST/");
        }
        ImGui::SameLine();
        if (emu_button(tr("Bug tracker"), 120.0f)) {
            emu_open_url("https://github.com/TheCawa/IST/issues/");
        }
        ImGui::SameLine();
        if (emu_button(tr("Documentation"), 130.0f)) {
            emu_open_url("https://thecawa.github.io/IST/");
        }

        ImGui::Spacing();
        ImGui::TextDisabled("%s", tr("Third-party libraries:"));
        ImGui::BulletText("SDL2 - zlib license");
        ImGui::BulletText("Dear ImGui - MIT license");
        ImGui::BulletText("stb_truetype, stb_textedit, stb_rectpack (inside ImGui) - MIT / public domain");
        ImGui::Spacing();
        if (emu_button(tr("Close"), 120.0f)) {
            ImGui::CloseCurrentPopup();
        }
        ImGui::EndPopup();
    }

    // --- Load ROM modal ---
    if (g_open_load_popup) {
        ImGui::OpenPopup(tr("Load ROM"));
        g_open_load_popup = false;
    }
    if (ImGui::BeginPopupModal(tr("Load ROM"), nullptr, ImGuiWindowFlags_AlwaysAutoResize)) {
        ImGui::Text(tr("File: %s"), g_rom_path);
        ImGui::InputText(tr("Load address"), g_load_addr_buf, sizeof(g_load_addr_buf));
        {
            uint32_t user_ram = cpu->backend ? cpu->backend->user_ram_start : 0x00060000;
            char hint[128];
            snprintf(hint, sizeof(hint), tr("User programs load at 0x%08X+; BIOS is loaded automatically."), user_ram);
            ImGui::TextDisabled("%s", hint);
        }
        if (g_load_error[0] != '\0') {
            ImGui::TextColored(emu_error_color(), "%s", g_load_error);
        }
        if (emu_button(tr("Load"), 120.0f)) {
            uint32_t addr = (uint32_t)strtoul(g_load_addr_buf, nullptr, 0);
            uint32_t user_ram = cpu->backend ? cpu->backend->user_ram_start : 0x00060000;
            // 0x00000000 is allowed as an explicit BIOS/ROM override.
            if (addr != 0x00000000 && addr < user_ram) {
                snprintf(g_load_error, sizeof(g_load_error),
                         tr("Address below 0x%08X is reserved for system ROM/MMIO/VRAM window (except 0x00000000 for ROM override)."), user_ram);
            } else if (cpu_load_file(cpu, g_rom_path, addr) == 0) {
                // Set execution entry point: ROM override starts at 0,
                // user programs start at their load address.
                uint32_t pc = (addr == 0x00000000) ? 0x00000000 : addr;
                cpu_set_reg(cpu, cpu->backend->pc_register, pc);
                g_cpu_running = true;
                if (g_window) {
                    char title[512];
                    snprintf(title, sizeof(title), "%s - %s @ 0x%08X",
                             g_current_backend ? g_current_backend->name : "cpu",
                             g_rom_path, addr);
                    SDL_SetWindowTitle(g_window, title);
                }
                ImGui::CloseCurrentPopup();
                g_load_error[0] = '\0';
            } else {
                snprintf(g_load_error, sizeof(g_load_error), "%s", tr("Failed to load file!"));
            }
        }
        ImGui::SameLine();
        if (emu_button(tr("Cancel"), 120.0f)) {
            ImGui::CloseCurrentPopup();
        }
        ImGui::EndPopup();
    }

    // --- Settings window (HELP > Preferences...) ---
    if (g_open_settings) {
        static char settings_title[256];
        ImGui::SetNextWindowSize(ImVec2(480, 0), ImGuiCond_FirstUseEver);
        if (ImGui::Begin(emu_tr_id(settings_title, sizeof(settings_title), "Settings"),
                         &g_open_settings, ImGuiWindowFlags_AlwaysAutoResize)) {
            ImGui::TextUnformatted(tr("Language"));
            const char* current_language = i18n_language_name(g_language);
            ImGui::SetNextItemWidth(220.0f);
            if (ImGui::BeginCombo("##language", current_language)) {
                for (int i = 0; i < i18n_language_count(); i++) {
                    bool selected = (i == g_language);
                    if (ImGui::Selectable(i18n_language_name(i), selected)) {
                        g_language = i;
                        i18n_set_language(g_language);
                        g_font_reload = true;
                    }
                    if (selected) ImGui::SetItemDefaultFocus();
                }
                ImGui::EndCombo();
            }

            ImGui::Separator();
            ImGui::TextUnformatted(tr("Discord Rich Presence"));
            if (ImGui::Checkbox(tr("Show what I'm playing in Discord"), &g_discord_enabled)) {
                discord_rpc_set_enabled(g_discord_enabled);
            }
            ImGui::TextDisabled(tr("Status: %s"), discord_rpc_status());
            if (g_discord_enabled && !discord_rpc_is_available()) {
                ImGui::TextDisabled("%s", tr("discord_partner_sdk.dll must be next to emulator.exe."));
            }

            ImGui::Separator();
            ImGui::TextUnformatted(tr("Updates"));
            if (ImGui::Checkbox(tr("Check for updates on start"), &g_check_updates)) {
                emulator_save_current_config(cpu);
            }
            if (ImGui::Button(tr("Check for updates..."))) {
                g_open_updates = true;
                updater_check_async();
            }

            ImGui::Separator();
            ImGui::TextUnformatted(tr("Appearance"));
            const char* theme_names[] = { tr("Light"), tr("Dark (VS Code)") };
            int theme_idx = (g_theme == EMU_THEME_DARK) ? 1 : 0;
            ImGui::SetNextItemWidth(220.0f);
            if (ImGui::BeginCombo(tr("Theme"), theme_names[theme_idx])) {
                for (int i = 0; i < 2; i++) {
                    bool selected = (i == theme_idx);
                    if (ImGui::Selectable(theme_names[i], selected)) {
                        g_theme = (i == 1) ? EMU_THEME_DARK : EMU_THEME_LIGHT;
                        emu_apply_theme(g_theme);
                    }
                    if (selected) ImGui::SetItemDefaultFocus();
                }
                ImGui::EndCombo();
            }

            ImGui::Separator();
            if (emu_button(tr("Save settings"), 140.0f)) {
                emulator_save_current_config(cpu);
            }
            ImGui::SameLine();
            if (emu_button(tr("Close"), 100.0f)) {
                g_open_settings = false;
            }
        }
        ImGui::End();
    }

    // --- Update window (HELP > Check for updates..., or a background result) ---
    // A normal window, not a modal popup: the close button in the title always
    // works, so the user can never get stuck in the update dialog.
    if (g_open_updates) {
        g_open_updates = false;
        g_updates_window = true;
    }
    if (g_updates_window) {
        const ImGuiIO& io = ImGui::GetIO();
        ImGui::SetNextWindowPos(ImVec2(io.DisplaySize.x * 0.5f, io.DisplaySize.y * 0.5f),
                                ImGuiCond_Appearing, ImVec2(0.5f, 0.5f));
        static char updates_title[256];
        ImGui::SetNextWindowSize(ImVec2(400, 0), ImGuiCond_Appearing);
        // No resize: the dialog has a fixed width and auto height.
        if (ImGui::Begin(emu_tr_id(updates_title, sizeof(updates_title), "Check for updates"),
                         &g_updates_window,
                         ImGuiWindowFlags_NoSavedSettings | ImGuiWindowFlags_NoResize |
                             ImGuiWindowFlags_AlwaysAutoResize)) {
            UpdateStatus status = updater_status();

            ImGui::Text(tr("Current version: %s"), IST_VERSION);
            ImGui::Spacing();

            if (status == UpdateStatus::Idle || status == UpdateStatus::Checking) {
                ImGui::TextUnformatted(tr("Checking for updates..."));
            } else if (status == UpdateStatus::UpToDate) {
                ImGui::Text(tr("You have the latest version (%s)."), updater_latest_version());
            } else if (status == UpdateStatus::Available) {
                ImGui::Text(tr("Version %s is available. You have %s."),
                            updater_latest_version(), IST_VERSION);
                if (emu_button(tr("Update now"), 140.0f)) {
                    updater_download_async();
                }
                ImGui::SameLine();
                if (emu_button(tr("Later"), 100.0f)) {
                    g_updates_window = false;
                }
            } else if (status == UpdateStatus::Downloading) {
                ImGui::TextUnformatted(tr("Downloading update..."));
            } else if (status == UpdateStatus::Ready) {
                ImGui::TextUnformatted(tr("Update downloaded. Restart the emulator to apply it."));
                if (emu_button(tr("Restart now"), 160.0f)) {
                    emulator_save_current_config(cpu);
                    if (updater_apply_and_restart()) {
                        emulator_shutdown();
                        exit(0);
                    }
                }
                ImGui::SameLine();
                if (emu_button(tr("Later"), 100.0f)) {
                    g_updates_window = false;
                }
            } else if (status == UpdateStatus::Error) {
                ImGui::TextColored(emu_error_color(), tr("Update error: %s"),
                                   updater_status_detail());
                if (emu_button(tr("Retry"), 120.0f)) {
                    updater_check_async();
                }
                ImGui::SameLine();
                if (emu_button(tr("Close"), 100.0f)) {
                    g_updates_window = false;
                }
            }

            // Keep the dialog open while the worker reports progress.
            if (status == UpdateStatus::Idle || status == UpdateStatus::Checking ||
                status == UpdateStatus::Downloading) {
                if (emu_button(tr("Later"), 100.0f)) {
                    g_updates_window = false;
                }
            }
        }
        ImGui::End();
    }

    ImGui::SetNextWindowPos(ImVec2(0, emu_chrome_height()));
    ImGui::SetNextWindowSize(ImVec2(ImGui::GetIO().DisplaySize.x, ImGui::GetIO().DisplaySize.y - emu_chrome_height()));

    ImGui::Begin("MasterWindow", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoBringToFrontOnFocus);

    // --- LEFT PANEL: screen ---
    ImGui::BeginChild("ScreenPanel", ImVec2((float)(display_w + 30), 0), true);
    {
        char screen_label[512];
        snprintf(screen_label, sizeof(screen_label), tr("SCREEN (%s)"),
                 g_vc ? g_vc->description : tr("none"));
        emu_text_ellipsis(screen_label);
    }
    ImGui::Separator();
    ImGui::SetNextItemWidth(150.0f);
    ImGui::SliderFloat(tr("Zoom"), &g_display_scale, 0.5f, 3.0f, "%.1fx");
    ImGui::Separator();
    if (screen_tex) {
        ImVec2 image_size = emu_screen_size((float)display_w, (float)display_h);
        ImGui::Image((void*)(intptr_t)screen_tex, image_size);
        emu_record_screen_rect(renderer, ImGui::GetItemRectMin(), ImGui::GetItemRectMax());
        if (ImGui::IsItemHovered() && ImGui::IsMouseClicked(0)) {
            emulator_capture_input();
        }
    } else {
        ImGui::TextUnformatted(tr("No video card initialized."));
    }
    ImGui::EndChild();
    ImGui::SameLine();

    // --- RIGHT PANEL: registers / state ---
    ImGui::BeginChild("ControlPanel", ImVec2(0, 0), true);

    if (ImGui::BeginTabBar("TabsContainer")) {

        static char tab_cpu_title[256];
        if (ImGui::BeginTabItem(emu_tr_id(tab_cpu_title, sizeof(tab_cpu_title), "CPU STATE"))) {
            ImGui::Spacing();

            // CPU control buttons
            if (g_cpu_running) {
                if (emu_button(tr("Pause"), 80.0f)) g_cpu_running = false;
            } else {
                if (emu_button(tr("Run"), 80.0f)) g_cpu_running = true;
            }
            ImGui::SameLine();
            if (emu_button(tr("Step"), 80.0f)) g_step_requested = true;
            ImGui::SameLine();
            if (emu_button(tr("Reset"), 80.0f)) { emulator_reset_cpu(cpu, memory, vram); g_cpu_running = true; }
            // Own line: long translated words do not fit next to the buttons.
            ImGui::Text(tr("Status: %s"), cpu->halted ? tr("HALTED") : (g_cpu_running ? tr("RUNNING") : tr("PAUSED")));

            ImGui::Separator();

            if (cpu->backend && cpu->backend->render_state) {
                cpu->backend->render_state(cpu);
            } else if (cpu->backend && cpu->backend->register_names) {
                if (ImGui::BeginTable("RegistersTable", 2, ImGuiTableFlags_NoBordersInBody)) {
                    int half = (cpu->backend->register_count + 1) / 2;
                    for (int col = 0; col < 2; col++) {
                        ImGui::TableNextColumn();
                        for (int i = 0; i < half; i++) {
                            int idx = col * half + i;
                            if (idx >= cpu->backend->register_count) break;
                            const char* name = cpu->backend->register_names[idx];
                            uint64_t val = cpu_get_reg(cpu, (uint8_t)idx);
                            ImGui::Text("%s = %08X", name, (unsigned int)val);
                        }
                    }
                    ImGui::EndTable();
                }
            }

            ImGui::Separator();
            if (cpu->backend) {
                ImGui::Text("IC = %08X", (unsigned int)cpu_get_reg(cpu, cpu->backend->pc_register));
                ImGui::Text("FL = %08X", (unsigned int)cpu_get_reg(cpu, cpu->backend->fl_register));
                ImGui::Text("SP = %08X", (unsigned int)cpu_get_reg(cpu, cpu->backend->sp_register));
            }
            ImGui::Spacing();
            ImGui::Text(tr("Halted = %s"), cpu->halted ? tr("YES") : tr("NO"));
            ImGui::Text(tr("IRQ    = %s"), cpu->irq_enabled ? tr("ON") : tr("OFF"));

            ImGui::EndTabItem();
        }

        if (ImGui::BeginTabItem("BIOS")) {
            ImGui::Spacing();
            render_bios_tab(cpu, memory, vram);
            ImGui::EndTabItem();
        }

        static char tab_mem_title[256];
        if (ImGui::BeginTabItem(emu_tr_id(tab_mem_title, sizeof(tab_mem_title), "MEMORY DUMP"))) {
            static char mem_addr_buf[32] = "0x00000000";
            static uint32_t dump_addr = 0;
            static uint32_t edit_addr = 0xFFFFFFFF;
            static char edit_buf[4] = "";
            static bool edit_activate = false;
            const uint32_t page_size = 256;

            ImGui::SetNextItemWidth(90.0f);
            ImGui::InputText(tr("Address"), mem_addr_buf, sizeof(mem_addr_buf),
                             ImGuiInputTextFlags_CharsHexadecimal | ImGuiInputTextFlags_CharsUppercase);
            ImGui::SameLine();
            if (ImGui::Button(tr("Go"))) {
                dump_addr = (uint32_t)strtoul(mem_addr_buf, nullptr, 0);
            }
            ImGui::SameLine();
            if (ImGui::Button("<")) {
                dump_addr = (dump_addr >= page_size) ? (dump_addr - page_size) : 0;
                snprintf(mem_addr_buf, sizeof(mem_addr_buf), "0x%08X", dump_addr);
            }
            ImGui::SameLine();
            if (ImGui::Button(">")) {
                dump_addr = (dump_addr + page_size < cpu->mem_size) ? (dump_addr + page_size) : dump_addr;
                snprintf(mem_addr_buf, sizeof(mem_addr_buf), "0x%08X", dump_addr);
            }
            ImGui::SameLine();
            if (ImGui::Button("BIOS")) {
                dump_addr = 0x00000000;
                snprintf(mem_addr_buf, sizeof(mem_addr_buf), "0x%08X", dump_addr);
            }
            ImGui::SameLine();
            if (ImGui::Button(tr("VBUFFER"))) {
                dump_addr = cpu->backend->vbuffer_base;
                snprintf(mem_addr_buf, sizeof(mem_addr_buf), "0x%08X", dump_addr);
            }
            ImGui::SameLine();
            if (ImGui::Button(tr("USER RAM"))) {
                dump_addr = cpu->backend ? cpu->backend->user_ram_start : 0x00060000;
                snprintf(mem_addr_buf, sizeof(mem_addr_buf), "0x%08X", dump_addr);
            }
            ImGui::Separator();

            if (ImGui::BeginTable("MemDumpTable", 18, ImGuiTableFlags_RowBg | ImGuiTableFlags_Borders | ImGuiTableFlags_SizingFixedFit)) {
                ImGui::TableSetupColumn(tr("Addr"), ImGuiTableColumnFlags_WidthFixed, 75.0f);
                for (int i = 0; i < 16; i++) {
                    char col_name[4];
                    snprintf(col_name, sizeof(col_name), "%X", i);
                    ImGui::TableSetupColumn(col_name, ImGuiTableColumnFlags_WidthFixed, 28.0f);
                }
                ImGui::TableSetupColumn("ASCII", ImGuiTableColumnFlags_WidthStretch);
                ImGui::TableHeadersRow();

                for (int row = 0; row < 16; row++) {
                    ImGui::TableNextRow();
                    uint32_t row_addr = dump_addr + (uint32_t)(row * 16);
                    ImGui::TableNextColumn();
                    ImGui::Text("%08X", row_addr);

                    char ascii[17];
                    for (int col = 0; col < 16; col++) {
                        uint32_t a = row_addr + (uint32_t)col;
                        uint8_t b = 0;
                        if (a < cpu->mem_size) {
                            b = cpu->mem[a];
                        }
                        ImGui::TableNextColumn();

                        if (a < cpu->mem_size && edit_addr == a) {
                            ImGui::SetNextItemWidth(-FLT_MIN);
                            if (edit_activate) {
                                ImGui::SetKeyboardFocusHere();
                            }
                            char edit_id[32];
                            snprintf(edit_id, sizeof(edit_id), "##edit_%08X", a);
                            bool entered = ImGui::InputText(edit_id, edit_buf, sizeof(edit_buf),
                                                 ImGuiInputTextFlags_CharsHexadecimal |
                                                 ImGuiInputTextFlags_CharsUppercase |
                                                 ImGuiInputTextFlags_EnterReturnsTrue);
                            bool cancelled = ImGui::IsKeyPressed(ImGuiKey_Escape);
                            if (entered) {
                                uint32_t val = (uint32_t)strtoul(edit_buf, nullptr, 16);
                                cpu->mem[a] = (uint8_t)(val & 0xFF);
                                edit_addr = 0xFFFFFFFF;
                                edit_activate = false;
                            } else if (cancelled) {
                                edit_addr = 0xFFFFFFFF;
                                edit_activate = false;
                            } else if (ImGui::IsItemDeactivated()) {
                                // Focus lost (clicked outside, Tab, etc.): save value.
                                uint32_t val = (uint32_t)strtoul(edit_buf, nullptr, 16);
                                cpu->mem[a] = (uint8_t)(val & 0xFF);
                                edit_addr = 0xFFFFFFFF;
                                edit_activate = false;
                            } else if (ImGui::IsItemActive() || ImGui::IsItemFocused()) {
                                // Input field is being interacted with; keep it open.
                                edit_activate = false;
                            } else if (!edit_activate) {
                                // Input field failed to take focus; close editor to avoid getting stuck.
                                edit_addr = 0xFFFFFFFF;
                            }
                        } else if (a < cpu->mem_size) {
                            char cell_id[32];
                            snprintf(cell_id, sizeof(cell_id), "%02X##cell_%08X", b, a);
                            ImGui::Selectable(cell_id, false, ImGuiSelectableFlags_AllowDoubleClick);
                            if (ImGui::IsItemHovered() && ImGui::IsMouseDoubleClicked(0)) {
                                edit_addr = a;
                                snprintf(edit_buf, sizeof(edit_buf), "%02X", b);
                                edit_activate = true;
                            }
                        } else {
                            ImGui::Text("--");
                        }
                        ascii[col] = (b >= 32 && b < 127) ? (char)b : '.';
                    }
                    ascii[16] = '\0';
                    ImGui::TableNextColumn();
                    ImGui::Text("%s", ascii);
                }
                ImGui::EndTable();
            }

            ImGui::EndTabItem();
        }

        ImGui::EndTabBar();
    }

    ImGui::Separator();
    ImGui::TextUnformatted(tr("CPU clock:"));
    ImGui::SameLine();
    ImGui::TextColored(ImVec4(0.0f, 0.7f, 0.0f, 1.0f), tr("%d steps/s"), g_steps_last_second);

    ImGui::EndChild();
    ImGui::End();

    emu_render_toast();
    ImGui::Render();
    const ImVec4 bg = ImGui::GetStyleColorVec4(ImGuiCol_WindowBg);
    SDL_SetRenderDrawColor(renderer,
        (Uint8)(bg.x * 255.0f), (Uint8)(bg.y * 255.0f), (Uint8)(bg.z * 255.0f), 255);
    SDL_RenderClear(renderer);
    ImGui_ImplSDLRenderer2_RenderDrawData(ImGui::GetDrawData(), renderer);
    emu_process_screenshot(renderer);
    SDL_RenderPresent(renderer);
    g_rendering = false;
}

// Map a physical SDL scancode + modifier state to an ASCII byte (shift/caps aware).
// Scancodes are layout-independent, so every key works the same regardless of
// the host keyboard layout (Russian, German, ...).

char emu_key_ascii(SDL_Scancode sc, Uint16 mod) {
    char c = keymap_ascii_from_scancode((int)sc);
    if (!c) return 0;
    // Only typeable text keys honor Shift/Caps. Control bytes (arrows 0x48/0x50,
    // DEL 0x7F, ...) must pass through unchanged even though their ASCII codes
    // collide with printable letters ('H'/'P').
    if (keymap_is_text_key((int)sc)) {
        c = keymap_apply_shift(c, (mod & KMOD_SHIFT) != 0, (mod & KMOD_CAPS) != 0);
    }
    return c;
}

// Map a physical SDL scancode to a PC set-1 scancode (0 if unmapped).
uint8_t emu_key_scancode(SDL_Scancode sc) {
    return keymap_set1_from_scancode((int)sc);
}

// Refresh the KBD_MODIFIER latch from the current SDL modifier state.
void emu_update_modifiers(Cpu* cpu, SDL_Event* e) {
    if (e->key.keysym.scancode == SDL_SCANCODE_TAB) {
        cpu->kbd_tab_down = (e->type == SDL_KEYDOWN);
    }
    Uint16 mod = e->key.keysym.mod;
    uint8_t m = 0;
    if (mod & KMOD_SHIFT) m |= KBD_MOD_SHIFT;
    if (mod & KMOD_CTRL)  m |= KBD_MOD_CTRL;
    if (mod & KMOD_ALT)   m |= KBD_MOD_ALT;
    if (mod & KMOD_CAPS)  m |= KBD_MOD_CAPS;
    if (mod & KMOD_GUI)   m |= KBD_MOD_WIN;
    if (cpu->kbd_tab_down) m |= KBD_MOD_TAB;
    input_set_modifiers(cpu, m);
}

bool emulator_handle_events(Cpu* cpu) {
    SDL_Event e;

    while (SDL_PollEvent(&e)) {
        if (e.type == SDL_QUIT) {
            return false;
        }

        if (e.type == SDL_WINDOWEVENT &&
            e.window.event == SDL_WINDOWEVENT_FOCUS_LOST) {
            if (g_input_captured) {
                emulator_release_input();
                input_set_modifiers(cpu, 0);
            }
            continue;
        }

        // Captured mode: keyboard/mouse go to the emulated CPU.
        if (g_input_captured) {
            if (emulator_handle_host_hotkeys(cpu, &e)) {
                continue;
            }

            if (e.type == SDL_KEYDOWN || e.type == SDL_KEYUP) {
                emu_update_modifiers(cpu, &e);

                if (e.type == SDL_KEYDOWN && !e.key.repeat) {
                    char c = emu_key_ascii(e.key.keysym.scancode, e.key.keysym.mod);
                    uint8_t sc = emu_key_scancode(e.key.keysym.scancode);
                    // Feed keys that have either an ASCII byte or a scancode:
                    // modifiers and other non-text keys must still reach
                    // KBD_SCANCODE (issue #40).
                    if (c || sc) {
                        input_feed_key_ex(cpu, c, sc);
                    }
                }
            }

            if (e.type == SDL_MOUSEMOTION) {
                input_mouse_move(cpu, e.motion.xrel, e.motion.yrel);
            }

            if (e.type == SDL_MOUSEBUTTONDOWN || e.type == SDL_MOUSEBUTTONUP) {
                bool pressed = (e.type == SDL_MOUSEBUTTONDOWN);
                input_mouse_button(cpu, e.button.button, pressed);
            }

            continue;
        }

        // Non-captured mode: events go only to ImGui/host frontend.
        // The emulated machine receives no input until explicit capture.
        if (emulator_handle_host_hotkeys(cpu, &e)) {
            continue;
        }

        ImGui_ImplSDL2_ProcessEvent(&e);
    }

    return true;
}

