// ------------------------------------------------------------------------------
//          gui_internal.hpp - shared state for the GUI emulator module
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------

#pragma once

#include "emulator.hpp"
#include "system.h"
#include "input.h"
#include "keymap.h"
#include "pit.h"
#include "psg.h"
#include "imgui.h"
#include "imgui_impl_sdl2.h"
#include "imgui_impl_sdlrenderer2.h"
#include "videocard.h"
#include "videocards.h"
#include "cpu_api.h"
#include "discord_rpc.h"
#include "i18n.hpp"
#include "screenshot.hpp"
#include "updater.hpp"

#include <cstring>
#include <cstdlib>
#include <cstdio>
#include <cctype>
#include <cstdarg>
#include <algorithm>
#include <string>
#include <vector>
#include <windows.h>
#include <commdlg.h>
#include <SDL_syswm.h>

// UI theme. Stored in emulator.cfg, applied on start and switchable at runtime.
enum EmuTheme {
    EMU_THEME_LIGHT = 0,
    EMU_THEME_DARK  = 1
};

// -----------------------------------------------------------------------------
// Global GUI state (defined in gui_state.cpp)
// -----------------------------------------------------------------------------
extern int g_display_width;
extern int g_display_height;
extern HWND g_emu_hwnd;
extern WNDPROC g_emu_old_wndproc;
extern bool g_rendering;
extern Cpu* g_lr_cpu;
extern SDL_Renderer* g_lr_renderer;
extern std::vector<uint8_t>* g_lr_mem;
extern std::vector<uint8_t>* g_lr_vram;
extern uint32_t g_video_time_ms;
extern uint32_t g_video_last_tick;
extern SDL_Rect g_screen_rect;
extern float g_ui_scale;

extern int g_steps_this_frame;
extern int g_steps_last_second;
extern int g_steps_accumulator;
extern Uint32 g_steps_last_time;

extern SDL_Window* g_window;
extern SDL_Renderer* g_renderer;
extern const VideoCard* g_vc;
extern const CpuBackend* g_current_backend;

extern float g_display_scale;
extern int g_psg_volume;
extern bool g_display_4_3;
extern bool g_bilinear;

extern char g_rom_path[MAX_PATH];
extern char g_load_addr_buf[32];
extern bool g_open_load_popup;
extern bool g_open_about_popup;
extern char g_load_error[128];
extern char g_disk_path[MAX_PATH];
extern int g_disk_drive_idx;

extern bool g_cpu_running;
extern bool g_step_requested;
extern CpuSpeedMode g_cpu_speed_mode;
extern int g_cpu_fixed_steps;
extern int g_cpu_max_steps;
extern int g_cpu_budget_ms;
extern size_t g_desired_ram_kb;
extern size_t g_desired_vram_kb;
extern int g_color_depth;
extern int g_theme;
extern bool g_open_settings;
extern bool g_open_updates;
extern bool g_updates_window;
extern bool g_discord_enabled;
extern int g_language;
extern bool g_check_updates;
extern bool g_font_reload;

extern bool g_input_captured;
extern bool g_scale_mode;

// BIOS browser state (defined in gui_bios.cpp)
extern char g_selected_bios_path[EMU_CONFIG_PATH_MAX];
extern bool g_bios_needs_scan;

// Shared texture (defined in gui_theme.cpp)
extern SDL_Texture* g_logo_tex;

// Height of the custom title bar (defined in gui_window.cpp)
extern const float EMU_TITLEBAR_HEIGHT;

// Shared helper functions
const char* emu_tr_id(char* buf, size_t size, const char* english);
bool emu_button(const char* label, float min_w);
bool emu_find_exe_file(const char* relative, char* out, size_t out_size);
bool emu_find_ui_font(char* out, size_t out_size);
void emu_apply_theme(int theme);
void emu_rebuild_ui_font(void);
void emu_open_url(const char* url);
void emu_logo_init(SDL_Renderer* renderer);
ImVec4 emu_success_color();
ImVec4 emu_error_color();
void emu_clamp_color_depth(const VideoCard* vc);

// Window chrome (gui_window.cpp)
void emu_install_frameless(SDL_Window* window);
SDL_HitTestResult SDLCALL emu_window_hit_test(SDL_Window* win,
                                              const SDL_Point* area,
                                              void* data);
void emu_window_minimize();
void emu_set_scale_mode(bool on);
void emu_window_toggle_maximize();
void emu_window_close();
void emu_window_drag_begin(void);
void emu_window_drag_update(void);
void emu_render_titlebar(void);
void emu_record_screen_rect(SDL_Renderer* renderer, ImVec2 p0, ImVec2 p1);
void emu_process_screenshot(SDL_Renderer* renderer);
void emu_render_toast(void);
float emu_chrome_height();
ImVec2 emu_screen_size(float box_w, float box_h);
void emu_text_ellipsis(const char* text);
void emu_live_resize_render(void);
void emu_toast(const char* text);
void emu_screenshot_copy(void);
void emu_screenshot_save(void);

// File dialogs and configuration (gui_config.cpp)
bool open_file_dialog(char* out_path, size_t max_len, const char* filter, const char* title);
bool save_file_dialog(char* out_path, size_t max_len, const char* filter,
                      const char* title, const char* def_ext);
std::string emu_exe_dir();
const char* emulator_config_file_path();
void cfg_copy(char* dst, size_t dst_size, const char* src);
void cfg_trim(char* s);
std::string normalize_path(const char* path);
bool paths_equal(const std::string& a, const char* b);

// BIOS browser (gui_bios.cpp)
void rescan_bios_files();
void render_bios_tab(Cpu* cpu, std::vector<uint8_t>& memory, std::vector<uint8_t>& vram);

// Emulator state (gui_state.cpp)
void emulator_set_input_capture(bool capture);
void emulator_capture_input(void);
void emulator_release_input(void);
bool emulator_handle_host_hotkeys(Cpu* cpu, SDL_Event* e);
void emulator_reset_cpu(Cpu* cpu, std::vector<uint8_t>& memory, std::vector<uint8_t>& vram);
bool save_machine_state(Cpu* cpu, const char* filename);
bool load_machine_state(Cpu* cpu, const char* filename, std::vector<uint8_t>& memory);
