// ------------------------------------------------------------------------------
//          gui_main.cpp - GUI emulator main entry point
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

#include <iostream>
#include <vector>
#include <string>
#include <cstdint>
#include <cstring>
#include <cstdlib>
#include <cstdio>
#include "backends.h"
#include "emulator.hpp"
#include "videocard.h"
#include "videocards.h"
#include "pit.h"
#include "discord_rpc.h"
#include "updater.hpp"
#include "i18n.hpp"
#include <windows.h>

static std::string get_exe_dir() {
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

static std::string resolve_bios_path(const char* user_path) {
    if (user_path) {
        FILE* f = fopen(user_path, "rb");
        if (f) { fclose(f); return user_path; }
        return user_path;
    }
    std::string exe_dir = get_exe_dir();
    const char* candidates[] = {
        "bios/i80148/CBIOS.bin",
        "roms/i80148/CBIOS.bin",
    };
    for (const char* cand : candidates) {
        std::string path = exe_dir.empty() ? cand : (exe_dir + "/" + cand);
        FILE* f = fopen(path.c_str(), "rb");
        if (f) { fclose(f); return path; }
    }
    return "";
}

// The GUI build has no console window. Pass --console to get one for log output.
static void emu_console_init(int argc, char* argv[]) {
    bool want_console = false;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--console") == 0) want_console = true;
    }
    if (!want_console || !AllocConsole()) return;

    freopen("CONOUT$", "w", stdout);
    freopen("CONOUT$", "w", stderr);
    freopen("CONIN$", "r", stdin);
    SetConsoleTitleA("IST Emulator log");
}

int main(int argc, char* argv[]) {
    emu_console_init(argc, argv);
    SetConsoleOutputCP(65001);

    // Register available CPU backends.
    cpu_backend_register(&g_cpu_backend_i80148);
    cpu_backend_register(&g_cpu_backend_i8046);

    // Restore the last used machine configuration. Command-line arguments below
    // take precedence over the stored values.
    // Translation files (localization/*.json next to the executable) are needed
    // before the stored language is applied.
    i18n_init();

    EmulatorConfig config;
    emulator_config_load(&config);
    emulator_apply_config(&config);

    // Remove the backup left by a previous self-update (issue #28).
    updater_cleanup_old_version();

    const VideoCard* vc = nullptr;
    if (config.video_card[0]) vc = videocard_find_by_name(config.video_card);
    if (!vc) vc = videocard_get_default();

    // Parse arguments. Usage: emulator [--console] [--cpu name] [--bios path] [--ram size] [--vram size] <file> [load_addr] [disk_image] [--vc name]
    const char* filename = nullptr;
    uint32_t load_addr = 0;
    bool load_addr_set = false;
    const char* disk_image = nullptr;
    const char* cpu_name = config.cpu[0] ? config.cpu : "i80148";
    bool cpu_from_cli = false;
    const char* bios_path = config.bios_path[0] ? config.bios_path : nullptr;
    bool bios_from_cli = false;
    const char* ram_size_str = nullptr;
    const char* vram_size_str = nullptr;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--ram") == 0) {
            if (i + 1 < argc) {
                ram_size_str = argv[++i];
            } else {
                emulator_show_error("--ram requires a size (e.g. 16M, 512K)");
                return 1;
            }
        } else if (strcmp(argv[i], "--vram") == 0) {
            if (i + 1 < argc) {
                vram_size_str = argv[++i];
            } else {
                emulator_show_error("--vram requires a size (e.g. 512K, 1M)");
                return 1;
            }
        } else if (strcmp(argv[i], "--vc") == 0) {
            if (i + 1 < argc) {
                const char* name = argv[++i];
                const VideoCard* chosen = videocard_find_by_name(name);
                if (!chosen) {
                    emulator_show_error("Unknown video card: %s", name);
                    videocard_print_list();
                    return 1;
                }
                vc = chosen;
            } else {
                emulator_show_error("--vc requires a video card name");
                videocard_print_list();
                return 1;
            }
        } else if (strcmp(argv[i], "--cpu") == 0) {
            if (i + 1 < argc) {
                cpu_name = argv[++i];
                cpu_from_cli = true;
            } else {
                emulator_show_error("--cpu requires a CPU name");
                cpu_backend_print_list();
                return 1;
            }
        } else if (strcmp(argv[i], "--bios") == 0) {
            if (i + 1 < argc) {
                bios_path = argv[++i];
                bios_from_cli = true;
            } else {
                emulator_show_error("--bios requires a path");
                return 1;
            }
        } else if (strcmp(argv[i], "--console") == 0) {
            // Handled in emu_console_init().
        } else if (!filename) {
            filename = argv[i];
        } else if (!load_addr_set) {
            load_addr = (uint32_t)strtoul(argv[i], nullptr, 0);
            load_addr_set = true;
        } else {
            disk_image = argv[i];
        }
    }

    const CpuBackend* backend = cpu_backend_find(cpu_name);
    if (!backend && !cpu_from_cli) {
        // Stored CPU is no longer available: fall back to the default.
        std::cerr << "[WARN] Unknown CPU in config: " << cpu_name << "\n";
        backend = cpu_backend_find("i80148");
    }
    if (!backend) {
        emulator_show_error("Unknown CPU backend: %s", cpu_name);
        cpu_backend_print_list();
        return 1;
    }

    size_t ram_size = backend->mem_size_default;
    size_t vram_size = backend->vram_size_default;
    if (ram_size_str) {
        ram_size = cpu_parse_size(ram_size_str);
        if (ram_size == 0) ram_size = backend->mem_size_default;
        if ((uint64_t)ram_size > CPU_MAX_MEM_SIZE) {
            emulator_show_error("RAM limit is 4G (got %s)", ram_size_str);
            return 1;
        }
    } else if (config.ram_kb > 0) {
        size_t kb = (size_t)config.ram_kb;
        if (kb < 64) kb = 64;
        if (kb > 4 * 1024 * 1024) kb = 4 * 1024 * 1024; // 4 GB limit
        ram_size = kb * 1024;
    }
    if (vram_size_str) {
        vram_size = cpu_parse_size(vram_size_str);
        if (vram_size == 0) vram_size = backend->vram_size_default;
        if ((uint64_t)vram_size > CPU_MAX_MEM_SIZE) {
            emulator_show_error("VRAM limit is 4G (got %s)", vram_size_str);
            return 1;
        }
    } else if (config.vram_kb > 0) {
        size_t kb = (size_t)config.vram_kb;
        if (kb < 64) kb = 64;
        if (kb > 4 * 1024 * 1024) kb = 4 * 1024 * 1024; // 4 GB limit
        vram_size = kb * 1024;
    }

    std::vector<uint8_t> memory(ram_size, 0);
    std::vector<uint8_t> vram(vram_size, 0);
    Cpu cpu;

    emulator_set_desired_ram_vram(ram_size / 1024, vram_size / 1024);
    cpu_init(&cpu, backend, memory.data(), ram_size, vram.data(), vram_size);
    cpu.gui_mode = true;
    pit_init(&cpu);

    // Restore the last used disk images (per drive).
    for (int i = 0; i < DISK_MAX_DRIVES; i++) {
        if (config.disk_paths[i][0]) {
            strncpy(cpu.disk_drives[i].image_path, config.disk_paths[i],
                    sizeof(cpu.disk_drives[i].image_path) - 1);
            cpu.disk_drives[i].image_path[sizeof(cpu.disk_drives[i].image_path) - 1] = '\0';
        }
    }

    SDL_Window* window = nullptr;
    SDL_Renderer* renderer = nullptr;
    if (!emulator_init(&window, &renderer, vc)) {
        emulator_show_error("Failed to initialize graphics subsystem: %s", SDL_GetError());
        return 1;
    }
    cpu.update_term_res = (vc && vc->update_term_res) ? vc->update_term_res : NULL;

    // Discord Rich Presence (optional; silently dormant when not configured).
    discord_rpc_init(IST_DISCORD_APP_ID, config.discord_rpc != 0);
    discord_rpc_set_details(backend->description);
    discord_rpc_set_state("Emulating IST hardware");

    // Background update check at startup (issue #28). Results are picked up by
    // the render loop, which opens the update dialog when one is available.
    if (config.check_updates) {
        updater_check_async();
    }

    std::cout << "=== IST Emulator Started ===\n";
    std::cout << "CPU: " << backend->description << "\n";
    std::cout << "Video card: " << vc->name << " - " << vc->description << "\n";

    bool run_program = (filename != nullptr);
    bool rom_override = run_program && load_addr_set && (load_addr == 0x00000000);

    // Resolve the BIOS to use: explicit --bios > last used BIOS > built-in default.
    std::string resolved_bios;
    if (bios_path) {
        FILE* bf = fopen(bios_path, "rb");
        if (bf) {
            fclose(bf);
            resolved_bios = bios_path;
        } else if (bios_from_cli) {
            std::cerr << "[WARN] BIOS file not found: " << bios_path << "\n";
        }
    }
    if (resolved_bios.empty()) {
        resolved_bios = resolve_bios_path(nullptr);
    }
    emulator_set_bios_path(resolved_bios.c_str());

    if (!run_program) {
        // No program given: load bios and boot from it.
        if (!resolved_bios.empty()) {
            if (cpu_load_file(&cpu, resolved_bios.c_str(), 0x00000000) != 0) {
                std::cerr << "[WARN] Failed to load BIOS from " << resolved_bios << "\n";
                // Continue anyway; user may supply their own ROM via the GUI.
            }
        } else {
            std::cerr << "[WARN] No default BIOS found. Use --bios <path> to specify one.\n";
        }
    }

    if (filename) {
        if (rom_override) {
            // Explicit ROM image replaces the default BIOS.
            if (cpu_load_file(&cpu, filename, 0x00000000) != 0) {
                emulator_show_error("Failed to load ROM/BIOS file: %s", filename);
                emulator_shutdown();
                return 1;
            }
        } else {
            // User programs always load into RAM unless an address was explicitly given.
            uint32_t user_ram = backend->user_ram_start;
            if (!load_addr_set) {
                load_addr = user_ram;
            }
            if (load_addr < user_ram) {
                emulator_show_error("User programs cannot be loaded below 0x%X "
                                    "(reserved for system ROM/MMIO/VRAM window).",
                                    (unsigned)user_ram);
                emulator_shutdown();
                return 1;
            }
            if (cpu_load_file(&cpu, filename, load_addr) != 0) {
                emulator_show_error("Failed to load binary file: %s", filename);
                emulator_shutdown();
                return 1;
            }
        }

        if (disk_image) {
            std::strncpy(cpu.disk_drives[0].image_path, disk_image, sizeof(cpu.disk_drives[0].image_path) - 1);
            cpu.disk_drives[0].image_path[sizeof(cpu.disk_drives[0].image_path) - 1] = '\0';
        }
    }

    // Set execution entry point: BIOS/ROM starts at 0, user programs start at load_addr.
    if (rom_override || !run_program) {
        cpu_set_reg(&cpu, backend->pc_register, 0x00000000);
    } else {
        cpu_set_reg(&cpu, backend->pc_register, load_addr);
    }

    bool running = true;
    Uint32 last_frame_time = SDL_GetTicks();
    while (running) {
        if (!emulator_handle_events(&cpu)) {
            running = false;
        }

        discord_rpc_tick();

        Uint32 now = SDL_GetTicks();
        Uint32 frame_elapsed = now - last_frame_time;
        last_frame_time = now;
        Uint32 frame_start = now;

        pit_step(&cpu, frame_elapsed);

        if (!cpu.halted) {
            if (emulator_is_running()) {
                CpuSpeedMode mode = emulator_get_speed_mode();
                int fixed_steps = emulator_get_fixed_steps();
                int max_steps = emulator_get_max_steps();
                // Every non-fixed mode is sliced by wall-clock time so a large
                // max_steps value cannot stall the UI for an entire frame.
                // Checking every 1024 steps keeps the timer call overhead off
                // the hot path; 1024 steps is a fraction of a millisecond.
                int budget_ms = emulator_get_frame_budget_ms();
                if (budget_ms < 1) budget_ms = 10;
                int steps = 0;

                while (!cpu.halted && steps < max_steps) {
                    if (cpu_step(&cpu) <= 0) break;
                    steps++;

                    if (mode == CPU_SPEED_FIXED && steps >= fixed_steps) break;
                    if (mode != CPU_SPEED_FIXED && (steps & 1023) == 0 &&
                        (int)(SDL_GetTicks() - frame_start) >= budget_ms) break;
                }
                emulator_report_steps(steps);
            } else if (emulator_consume_step()) {
                cpu_step(&cpu);
                emulator_report_steps(1);
            } else {
                emulator_report_steps(0);
            }
        }

        emulator_render(&cpu, renderer, memory, vram);
        Uint32 render_elapsed = SDL_GetTicks() - frame_start;
        if (render_elapsed < 16) {
            SDL_Delay(16 - render_elapsed);
        }
    }

    // Remember the last used machine configuration for the next launch.
    emulator_save_current_config(&cpu);

    pit_shutdown(&cpu);
    emulator_shutdown();
    std::cout << "Emulator closed safely.\n";
    return 0;
}
