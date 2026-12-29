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

// Display configuration: logical size of the screen panel in pixels.
// The physical video-card texture size is controlled by VC_MODE (0x2001A),
// while these values control the host window / panel size and zoom.
static int g_display_width = 640;
static int g_display_height = 400;
static HWND    g_emu_hwnd = nullptr;
static WNDPROC g_emu_old_wndproc = nullptr;
static bool g_rendering = false;
static Cpu* g_lr_cpu = nullptr;
static SDL_Renderer* g_lr_renderer = nullptr;
static std::vector<uint8_t>* g_lr_mem = nullptr;
static std::vector<uint8_t>* g_lr_vram = nullptr;
static void emu_live_resize_render(void);
static uint32_t g_video_time_ms = 0;
static uint32_t g_video_last_tick = 0;
static SDL_Rect g_screen_rect = {0, 0, 0, 0};
static float g_ui_scale = 1.0f;
extern "C" uint32_t emu_video_ticks(void) { return g_video_time_ms; }

// CPU frequency indicator state.
static int g_steps_this_frame = 0;
static int g_steps_last_second = 0;
static int g_steps_accumulator = 0;
static Uint32 g_steps_last_time = 0;

static SDL_Window* g_window = nullptr;
static SDL_Renderer* g_renderer = nullptr;
static const VideoCard* g_vc = nullptr;
static const CpuBackend* g_current_backend = nullptr;

// Display scale factor for the screen panel (like browser zoom).
static float g_display_scale = 1.0f;

// PSG master volume in percent (SYSTEM menu slider).
static int g_psg_volume = 100;

// Output options (GRAPHICS menu).
static bool g_display_4_3 = false;   // letterbox/pillarbox the screen to 4:3
static bool g_bilinear   = false;    // linear texture filtering (smoothing)

// "Open ROM..." state
static char g_rom_path[MAX_PATH] = "";
static char g_load_addr_buf[32] = "0x00060000";
static bool g_open_load_popup = false;
static bool g_open_about_popup = false;
static char g_load_error[128] = "";

// "Open Disk Image..." state
static char g_disk_path[MAX_PATH] = "";
static int g_disk_drive_idx = 0;

// CPU control state
static bool g_cpu_running = true;
static bool g_step_requested = false;

// CPU speed settings
static CpuSpeedMode g_cpu_speed_mode = CPU_SPEED_ADAPTIVE;
static int g_cpu_fixed_steps = 50;
static int g_cpu_max_steps = 100000;
static int g_cpu_budget_ms = 10;

// RAM/VRAM sizes requested by the user (applied on Reset CPU / CPU switch).
static size_t g_desired_ram_kb = 0;
static size_t g_desired_vram_kb = 0;

// Video color depth: 4 = 16 colors, 8 = 256 colors (VGA).
static int g_color_depth = 8;

// UI theme. Stored in emulator.cfg, applied on start and switchable at runtime.
enum EmuTheme {
    EMU_THEME_LIGHT = 0,
    EMU_THEME_DARK  = 1
};
static int g_theme = EMU_THEME_LIGHT;

// Settings window (HELP > Preferences...).
static bool g_open_settings = false;
static bool g_open_updates = false;      // request to show the update window
static bool g_updates_window = false;    // update window is open
static bool g_discord_enabled = true;
static int g_language = EMU_LANG_ENGLISH;      // Stored in emulator.cfg (#24)
static bool g_check_updates = false;            // Check on start (#28)
static bool g_font_reload = false;              // Rebuild the atlas after a language change

// Translated labels change with the language, so their ImGui IDs would change
// too and windows/tabs would jump to a saved position of another language.
// The "###id" suffix gives a fixed ID; ImGui does not draw it.
static const char* emu_tr_id(char* buf, size_t size, const char* english) {
    snprintf(buf, size, "%s###%s", tr(english), english);
    return buf;
}

static bool emu_button(const char* label, float min_w) {
    const float text_w = ImGui::CalcTextSize(label, nullptr, true).x
                       + ImGui::GetStyle().FramePadding.x * 2.0f;
    const float w = (text_w > min_w) ? text_w : min_w;
    return ImGui::Button(label, ImVec2(w, 0.0f));
}

// Screenshots (issue #15). 0 = none, 1 = copy to the clipboard, 2 = save PNG.
static int  g_screenshot_action = 0;
static char g_screenshot_path[MAX_PATH] = "";
static char g_toast_text[600] = "";
static Uint32 g_toast_until = 0;

static bool emu_find_exe_file(const char* relative, char* out, size_t out_size) {
    char exe_path[MAX_PATH] = "";
    const DWORD n = GetModuleFileNameA(nullptr, exe_path, sizeof(exe_path));
    if (n == 0 || n >= sizeof(exe_path)) return false;
    char* slash = strrchr(exe_path, '\\');
    if (!slash) return false;
    *slash = '\0';
    snprintf(out, out_size, "%s\\%s", exe_path, relative);
    FILE* f = fopen(out, "rb");
    if (!f) return false;
    fclose(f);
    return true;
}

static bool emu_find_ui_font(char* out, size_t out_size) {
    if (emu_find_exe_file("fonts\\standard.ttf", out, out_size)) return true;
    char windows_dir[MAX_PATH] = "";
    if (GetWindowsDirectoryA(windows_dir, sizeof(windows_dir)) == 0) return false;
    const char* candidates[] = { "\\Fonts\\segoeui.ttf", "\\Fonts\\arial.ttf" };
    for (const char* candidate : candidates) {
        snprintf(out, out_size, "%s%s", windows_dir, candidate);
        FILE* f = fopen(out, "rb");
        if (f) { fclose(f); return true; }
    }
    return false;
}

static void emu_apply_theme(int theme);

static void emu_rebuild_ui_font(void) {
    ImGuiIO& io = ImGui::GetIO();
    io.Fonts->ClearFonts();
    char font_path[MAX_PATH] = "";
    const float px = (float)((int)(16.0f * g_ui_scale + 0.5f));
    bool loaded = false;
    if (emu_find_ui_font(font_path, sizeof(font_path))) {
        ImFontConfig cfg;
        cfg.OversampleH = 1;
        cfg.OversampleV = 1;
        cfg.PixelSnapH = true;
        ImFont* font = io.Fonts->AddFontFromFileTTF(
            font_path, px, &cfg, io.Fonts->GetGlyphRangesCyrillic());
        loaded = (font != nullptr);
    }
    if (!loaded) io.Fonts->AddFontDefault();

    ImGuiStyle& st = ImGui::GetStyle();
    st = ImGuiStyle();
    emu_apply_theme(g_theme);
    st.ScaleAllSizes(g_ui_scale);
}

// Open a URL in the host browser (Help > About links).
static void emu_open_url(const char* url) {
#if SDL_VERSION_ATLEAST(2, 0, 14)
    SDL_OpenURL(url);
#else
    (void)url;
#endif
}

// The GUI build has no console, so failures are shown in an error window.
void emulator_show_error(const char* fmt, ...) {
    char msg[1024];
    va_list args;
    va_start(args, fmt);
    vsnprintf(msg, sizeof(msg), fmt, args);
    va_end(args);

    fprintf(stderr, "[ERROR] %s\n", msg);
    MessageBoxA(nullptr, msg, "IST Emulator", MB_OK | MB_ICONERROR);
}

// ------------------------------------------------------------------------------
//  Project logo (About dialog)
//
//  windres embeds logo.ico in the executable as Windows icon resources (RT_ICON).
//  The image is decoded to RGBA and uploaded as a texture, so the program needs
//  no image file at runtime.
// ------------------------------------------------------------------------------
static SDL_Texture* g_logo_tex = nullptr;

// Decode one RT_ICON image (32-bit DIB, bottom-up BGRA) to top-down RGBA.
static bool emu_logo_load_rgba(int id, std::vector<unsigned char>& rgba, int& w, int& h) {
    HRSRC res = FindResourceA(nullptr, MAKEINTRESOURCEA(id), (LPCSTR)RT_ICON);
    if (!res) return false;

    const DWORD size = SizeofResource(nullptr, res);
    const unsigned char* data = (const unsigned char*)LockResource(LoadResource(nullptr, res));
    if (!data || size < sizeof(BITMAPINFOHEADER)) return false;

    const BITMAPINFOHEADER* bih = (const BITMAPINFOHEADER*)data;
    if (bih->biBitCount != 32 || bih->biCompression != BI_RGB) return false;

    w = (int)bih->biWidth;
    h = (int)(bih->biHeight / 2);  // image pixels followed by the AND mask
    const size_t offset = bih->biSize + (size_t)bih->biClrUsed * 4;
    if (w <= 0 || h <= 0 || size < offset + (size_t)w * h * 4) return false;

    rgba.resize((size_t)w * h * 4);
    for (int y = 0; y < h; y++) {
        const unsigned char* src = data + offset + (size_t)(h - 1 - y) * w * 4;
        unsigned char* dst = rgba.data() + (size_t)y * w * 4;
        for (int x = 0; x < w * 4; x += 4) {
            dst[x + 0] = src[x + 2];  // R (the DIB stores BGRA)
            dst[x + 1] = src[x + 1];  // G
            dst[x + 2] = src[x + 0];  // B
            dst[x + 3] = src[x + 3];  // A
        }
    }
    return true;
}

static LRESULT CALLBACK emu_frameless_wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_NCCALCSIZE:
        if (wp) {
            NCCALCSIZE_PARAMS* p = reinterpret_cast<NCCALCSIZE_PARAMS*>(lp);
            if (IsZoomed(hwnd)) {
                // При максимизации rect окна вылезает за work area на невидимую
                // рамку — прижимаем клиент, чтобы верх заголовка не обрезало.
                HMONITOR mon = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
                MONITORINFO mi; mi.cbSize = sizeof(mi);
                if (GetMonitorInfoA(mon, &mi)) p->rgrc[0] = mi.rcWork;
            }
            return 0; // клиент = всё окно (нативный caption/рамка скрыты)
        }
        break;
    case WM_NCACTIVATE: return TRUE; // не перерисовывать нативную рамку при активации
    case WM_NCPAINT:    return 0;    // нечего рисовать в non-client
    case WM_SIZE: {
        LRESULT r = CallWindowProcA(g_emu_old_wndproc, hwnd, msg, wp, lp);
        if (wp != SIZE_MINIMIZED && !g_rendering)
            emu_live_resize_render();
        return r;
    }
    }
    return CallWindowProcA(g_emu_old_wndproc, hwnd, msg, wp, lp);
}

static void emu_install_frameless(SDL_Window* window) {
    SDL_SysWMinfo wm;
    SDL_VERSION(&wm.version);
    if (!SDL_GetWindowWMInfo(window, &wm) || wm.subsystem != SDL_SYSWM_WINDOWS) return;
    HWND hwnd = wm.info.win.window; // в SDL2 поле .window (в SDL3 было бы .hwnd)
    g_emu_hwnd = hwnd;
    g_emu_old_wndproc = (WNDPROC)SetWindowLongPtrA(hwnd, GWLP_WNDPROC, (LONG_PTR)emu_frameless_wndproc);
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

// Upload the largest embedded icon (128x128 in logo.ico) as a texture.
static void emu_logo_init(SDL_Renderer* renderer) {
    std::vector<unsigned char> best, pixels;
    int bw = 0, bh = 0, w = 0, h = 0;
    for (int id = 1; id <= 4; id++) {  // 128, 64, 48 and 32 pixel images
        if (emu_logo_load_rgba(id, pixels, w, h) && w > bw) {
            bw = w;
            bh = h;
            best.swap(pixels);
        }
    }
    if (!bw) return;

    g_logo_tex = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_STATIC, bw, bh);
    if (!g_logo_tex) return;

    SDL_SetTextureBlendMode(g_logo_tex, SDL_BLENDMODE_BLEND);
#if SDL_VERSION_ATLEAST(2, 0, 12)
    SDL_SetTextureScaleMode(g_logo_tex, SDL_ScaleModeLinear);
#endif
    SDL_UpdateTexture(g_logo_tex, nullptr, best.data(), bw * 4);
}

// Green used for status messages; the light-theme green is unreadable on dark.
static ImVec4 emu_success_color() {
    return (g_theme == EMU_THEME_DARK) ? ImVec4(0.36f, 0.78f, 0.36f, 1.0f)
                                       : ImVec4(0.15f, 0.45f, 0.15f, 1.0f);
}

// Red used for error messages.
static ImVec4 emu_error_color() {
    return (g_theme == EMU_THEME_DARK) ? ImVec4(1.00f, 0.42f, 0.42f, 1.0f)
                                       : ImVec4(0.80f, 0.10f, 0.10f, 1.0f);
}

static void emu_clamp_color_depth(const VideoCard* vc) {
    if (vc != &g_videocard_scva && g_color_depth == 65536) g_color_depth = 256;
}

// Apply the selected theme to the current ImGui context. Can be called at
// runtime: ImGui re-reads the style every frame.
static void emu_apply_theme(int theme) {
    ImGuiStyle& style = ImGui::GetStyle();

    if (theme != EMU_THEME_DARK) {
        ImGui::StyleColorsLight();
        return;
    }

    ImGui::StyleColorsDark();

    // VS Code "Dark+" inspired palette.
    const ImVec4 bg          = ImVec4(0.118f, 0.118f, 0.118f, 1.00f); // #1E1E1E
    const ImVec4 panel       = ImVec4(0.145f, 0.145f, 0.149f, 1.00f); // #252526
    const ImVec4 border      = ImVec4(0.235f, 0.235f, 0.235f, 1.00f); // #3C3C3C
    const ImVec4 frame       = ImVec4(0.165f, 0.176f, 0.180f, 1.00f); // #2A2D2E
    const ImVec4 frame_hover = ImVec4(0.200f, 0.216f, 0.220f, 1.00f);
    const ImVec4 accent      = ImVec4(0.000f, 0.478f, 0.800f, 1.00f); // #007ACC
    const ImVec4 accent_dim  = ImVec4(0.035f, 0.278f, 0.443f, 1.00f); // #094771
    const ImVec4 text        = ImVec4(0.800f, 0.800f, 0.800f, 1.00f); // #CCCCCC
    const ImVec4 text_dim    = ImVec4(0.431f, 0.463f, 0.510f, 1.00f); // #6E7681

    ImVec4* c = style.Colors;
    c[ImGuiCol_Text]                 = text;
    c[ImGuiCol_TextDisabled]         = text_dim;
    c[ImGuiCol_WindowBg]             = bg;
    c[ImGuiCol_ChildBg]              = bg;
    c[ImGuiCol_PopupBg]              = panel;
    c[ImGuiCol_Border]               = border;
    c[ImGuiCol_BorderShadow]         = ImVec4(0.0f, 0.0f, 0.0f, 0.0f);
    c[ImGuiCol_FrameBg]              = frame;
    c[ImGuiCol_FrameBgHovered]       = frame_hover;
    c[ImGuiCol_FrameBgActive]        = accent_dim;
    c[ImGuiCol_TitleBg]              = panel;
    c[ImGuiCol_TitleBgActive]        = frame;
    c[ImGuiCol_TitleBgCollapsed]     = panel;
    c[ImGuiCol_MenuBarBg]            = panel;
    c[ImGuiCol_ScrollbarBg]          = bg;
    c[ImGuiCol_ScrollbarGrab]        = ImVec4(0.290f, 0.290f, 0.290f, 1.00f);
    c[ImGuiCol_ScrollbarGrabHovered] = ImVec4(0.350f, 0.350f, 0.350f, 1.00f);
    c[ImGuiCol_ScrollbarGrabActive]  = ImVec4(0.420f, 0.420f, 0.420f, 1.00f);
    c[ImGuiCol_CheckMark]            = text;
    c[ImGuiCol_SliderGrab]           = accent;
    c[ImGuiCol_SliderGrabActive]     = ImVec4(0.102f, 0.596f, 0.925f, 1.00f);
    c[ImGuiCol_Button]               = ImVec4(0.184f, 0.184f, 0.192f, 1.00f);
    c[ImGuiCol_ButtonHovered]        = frame_hover;
    c[ImGuiCol_ButtonActive]         = accent_dim;
    c[ImGuiCol_Header]               = frame;
    c[ImGuiCol_HeaderHovered]        = frame_hover;
    c[ImGuiCol_HeaderActive]         = accent_dim;
    c[ImGuiCol_Separator]            = border;
    c[ImGuiCol_SeparatorHovered]     = accent;
    c[ImGuiCol_SeparatorActive]      = accent;
    c[ImGuiCol_ResizeGrip]           = ImVec4(0.290f, 0.290f, 0.290f, 0.60f);
    c[ImGuiCol_ResizeGripHovered]    = accent;
    c[ImGuiCol_ResizeGripActive]     = accent;
    c[ImGuiCol_Tab]                  = panel;
    c[ImGuiCol_TabHovered]           = frame_hover;
    c[ImGuiCol_TabSelected]          = bg;
    c[ImGuiCol_TabSelectedOverline]  = accent;
    c[ImGuiCol_TabDimmed]            = panel;
    c[ImGuiCol_TabDimmedSelected]    = bg;
    c[ImGuiCol_TabDimmedSelectedOverline] = ImVec4(0.400f, 0.400f, 0.400f, 1.00f);
    c[ImGuiCol_TableHeaderBg]        = panel;
    c[ImGuiCol_TableBorderStrong]    = border;
    c[ImGuiCol_TableBorderLight]     = ImVec4(0.180f, 0.180f, 0.180f, 1.00f);
    c[ImGuiCol_TableRowBg]           = ImVec4(0.0f, 0.0f, 0.0f, 0.0f);
    c[ImGuiCol_TableRowBgAlt]        = ImVec4(1.0f, 1.0f, 1.0f, 0.03f);
    c[ImGuiCol_TextSelectedBg]       = accent_dim;
    c[ImGuiCol_NavCursor]            = accent;
}

static std::wstring utf8_to_wide(const char* s) {
    if (!s || !s[0]) return std::wstring();
    int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, nullptr, 0);
    if (n <= 0) return std::wstring();
    std::wstring out((size_t)(n - 1), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s, -1, out.data(), n);
    return out;
}

static std::string wide_to_utf8(const wchar_t* w) {
    if (!w || !w[0]) return std::string();
    int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr);
    if (n <= 0) return std::string();
    std::string out((size_t)(n - 1), '\0');
    WideCharToMultiByte(CP_UTF8, 0, w, -1, out.data(), n, nullptr, nullptr);
    return out;
}

static std::wstring utf8_filter_to_wide(const char* filter) {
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

// -----------------------------------------------------------------------------
// BIOS browser state (files under i80148/PC48/BIOS/<cpu-model>/*.bin).
// -----------------------------------------------------------------------------
struct BiosEntry {
    std::string path;
    std::string name;
    std::string model;  // first-level subdirectory, empty for the root folder
};

static char g_bios_root[MAX_PATH] = "";
static char g_selected_bios_path[EMU_CONFIG_PATH_MAX] = "";
static char g_bios_status[192] = "";
static bool g_bios_needs_scan = true;
static bool g_bios_only_current = false;
static int  g_bios_selected = -1;
static std::vector<BiosEntry> g_bios_entries;

// Input capture state: when true, keyboard/mouse events go to the emulated CPU.
static bool g_input_captured = false;
static bool g_scale_mode = false;
static void emu_set_scale_mode(bool on);
static void emulator_reset_cpu(Cpu* cpu, std::vector<uint8_t>& memory, std::vector<uint8_t>& vram);

// Short status message in the bottom-right corner of the window.
static void emu_toast(const char* text) {
    snprintf(g_toast_text, sizeof(g_toast_text), "%s", text ? text : "");
    g_toast_until = SDL_GetTicks() + 3000;
}

static bool save_file_dialog(char* out_path, size_t max_len, const char* filter,
                             const char* title, const char* def_ext);

static void emu_screenshot_copy(void) {
    g_screenshot_action = 1;
}

static void emu_screenshot_save(void) {
    char path[MAX_PATH] = "";
    if (!save_file_dialog(path, sizeof(path),
                          "PNG image (*.png)\0*.png\0All files (*.*)\0*.*\0",
                          tr("Save screenshot"), "png"))
        return;
    snprintf(g_screenshot_path, sizeof(g_screenshot_path), "%s", path);
    g_screenshot_action = 2;
}

// Native Windows file-open dialog
static bool open_file_dialog(char* out_path, size_t max_len, const char* filter, const char* title) {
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

static bool save_file_dialog(char* out_path, size_t max_len, const char* filter,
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

static std::string emu_exe_dir() {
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

static const char* emulator_config_file_path() {
    static std::string path;
    if (path.empty()) {
        std::string dir = emu_exe_dir();
        path = dir.empty() ? std::string("emulator.cfg") : (dir + "/emulator.cfg");
    }
    return path.c_str();
}

static void cfg_copy(char* dst, size_t dst_size, const char* src) {
    if (!dst || dst_size == 0) return;
    if (!src) src = "";
    snprintf(dst, dst_size, "%s", src);
}

static void cfg_trim(char* s) {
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
static std::string normalize_path(const char* path) {
    if (!path || !path[0]) return "";
    char buf[MAX_PATH * 2];
    DWORD len = GetFullPathNameA(path, sizeof(buf), buf, nullptr);
    std::string out = (len > 0 && len < sizeof(buf)) ? std::string(buf) : std::string(path);
    for (char& c : out) {
        if (c == '/') c = '\\';
    }
    return out;
}

static bool paths_equal(const std::string& a, const char* b) {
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

bool emulator_is_running() { return g_cpu_running; }
bool emulator_consume_step() {
    if (g_step_requested) {
        g_step_requested = false;
        return true;
    }
    return false;
}

bool emulator_is_input_captured(void) { return g_input_captured; }

static void emulator_set_input_capture(bool capture) {
    g_input_captured = capture;
    if (g_window) {
        SDL_SetWindowGrab(g_window, capture ? SDL_TRUE : SDL_FALSE);
        SDL_SetRelativeMouseMode(capture ? SDL_TRUE : SDL_FALSE);
    }
    SDL_ShowCursor(capture ? SDL_DISABLE : SDL_ENABLE);
}

static void emulator_capture_input(void) {
    emulator_set_input_capture(true);
}

static void emulator_release_input(void) {
    emulator_set_input_capture(false);
}

static bool emulator_handle_host_hotkeys(Cpu* cpu, SDL_Event* e) {
    if (!cpu || !e) return false;
    if (e->type != SDL_KEYDOWN || e->key.repeat) return false;

    // Screenshots also work while the emulated machine has input capture,
    // because ImGui does not receive key events in that mode.
    if (g_input_captured && e->key.keysym.scancode == SDL_SCANCODE_F12) {
        if (e->key.keysym.mod & KMOD_CTRL) emu_screenshot_save();
        else emu_screenshot_copy();
        return true;
    }

    Uint16 mod = e->key.keysym.mod;
    if (!(mod & KMOD_CTRL) || !(mod & KMOD_ALT)) return false;

    SDL_Scancode sc = e->key.keysym.scancode;

    if (sc == SDL_SCANCODE_G) {
        if (g_input_captured) {
            emulator_release_input();
            input_set_modifiers(cpu, 0);
        }
        return true;
    }
    if (sc == SDL_SCANCODE_F) {
        emu_set_scale_mode(!g_scale_mode);
        return true;
    }

    if (mod & KMOD_SHIFT) {
        if (sc == SDL_SCANCODE_R) {
            if (g_lr_mem && g_lr_vram) {
                emulator_reset_cpu(cpu, *g_lr_mem, *g_lr_vram);
                g_cpu_running = true;
            }
            return true;
        }
        if (sc == SDL_SCANCODE_P) {
            g_cpu_running = !g_cpu_running;
            return true;
        }
        if (sc == SDL_SCANCODE_S) {
            g_cpu_running = false;
            g_step_requested = true;
            return true;
        }
    }

    return false;
}

static void emulator_reset_cpu(Cpu* cpu, std::vector<uint8_t>& memory, std::vector<uint8_t>& vram) {
    // Apply desired RAM/VRAM sizes before reset.
    size_t ram_kb = g_desired_ram_kb ? g_desired_ram_kb
                   : (cpu->backend ? cpu->backend->mem_size_default / 1024 : 16 * 1024);
    size_t vram_kb = g_desired_vram_kb ? g_desired_vram_kb
                    : (cpu->backend ? cpu->backend->vram_size_default / 1024 : 512);
    const size_t max_kb = CPU_MAX_MEM_SIZE / 1024;  // 4 GB limit
    if (ram_kb > max_kb) ram_kb = max_kb;
    if (vram_kb > max_kb) vram_kb = max_kb;
    size_t ram_bytes = ram_kb * 1024;
    size_t vram_bytes = vram_kb * 1024;

    if (memory.size() != ram_bytes || vram.size() != vram_bytes) {
        memory.assign(ram_bytes, 0);
        vram.assign(vram_bytes, 0);
        cpu->mem = memory.data();
        cpu->mem_size = memory.size();
        cpu->vram = vram.data();
        cpu->vram_size = vram.size();
    }

    cpu_reset(cpu);
    if (g_vc && g_vc->reset) {
        g_vc->reset(cpu);
    }
    cpu->update_term_res = (g_vc && g_vc->update_term_res) ? g_vc->update_term_res : NULL;
    // Clear RAM above the BIOS/CMOS reserved region (0x00020000..end).
    const uint32_t ram_start = 0x00020000;
    if (ram_start < cpu->mem_size) {
        memset(cpu->mem + ram_start, 0, cpu->mem_size - ram_start);
    }
    // Clear VRAM.
    if (cpu->vram && cpu->vram_size > 0) {
        memset(cpu->vram, 0, cpu->vram_size);
    }
    // Reset PC48 default video card mode select to 80x25 text mode.
    const uint32_t vc_mode_addr = 0x0002001A;
    if (vc_mode_addr < cpu->mem_size) {
        cpu->mem[vc_mode_addr] = 0;
        cpu->screen_dirty = true;
    }
}

void emulator_set_speed_mode(CpuSpeedMode mode) { g_cpu_speed_mode = mode; }
CpuSpeedMode emulator_get_speed_mode(void) { return g_cpu_speed_mode; }
void emulator_set_fixed_steps(int steps) { g_cpu_fixed_steps = steps > 0 ? steps : 1; }
int  emulator_get_fixed_steps(void) { return g_cpu_fixed_steps; }
void emulator_set_max_steps(int steps) { g_cpu_max_steps = steps > 0 ? steps : 1; }
int  emulator_get_max_steps(void) { return g_cpu_max_steps; }
int  emulator_get_frame_budget_ms(void) { return g_cpu_budget_ms; }

void emulator_set_desired_ram_vram(size_t ram_kb, size_t vram_kb) {
    const size_t max_kb = CPU_MAX_MEM_SIZE / 1024;  // 4 GB limit
    if (ram_kb > max_kb) ram_kb = max_kb;
    if (vram_kb > max_kb) vram_kb = max_kb;
    g_desired_ram_kb = ram_kb;
    g_desired_vram_kb = vram_kb;
}

void emulator_report_steps(int steps) {
    g_steps_this_frame = steps;
    g_steps_accumulator += steps;
    Uint32 now = SDL_GetTicks();
    if (now - g_steps_last_time >= 1000) {
        g_steps_last_second = g_steps_accumulator;
        g_steps_accumulator = 0;
        g_steps_last_time = now;
    }
}

// Defined with the custom window chrome below.
static SDL_HitTestResult SDLCALL emu_window_hit_test(SDL_Window* win,
                                                     const SDL_Point* area,
                                                     void* data);

bool emulator_init(SDL_Window** out_window, SDL_Renderer** out_renderer, const VideoCard* vc) {
    if (!vc) vc = videocard_get_default();
    g_vc = vc;
    SDL_SetHint("SDL_BORDERLESS_WINDOWED_STYLE", "1");
    SDL_SetHint("SDL_BORDERLESS_RESIZABLE_STYLE", "1");
    SDL_SetHint(SDL_HINT_WINDOWS_DPI_AWARENESS, "permonitorv2");
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_TIMER | SDL_INIT_AUDIO) < 0) return false;

    psg_audio_init();

    // Borderless window: the title bar is drawn by the emulator (issue #26).
    g_window = SDL_CreateWindow("IST Emulator",
                                SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                                1150, 680,
                                SDL_WINDOW_SHOWN | SDL_WINDOW_RESIZABLE |
                                SDL_WINDOW_BORDERLESS);
    if (!g_window) return false;
    SDL_SetWindowMinimumSize(g_window, 800, 500);
    SDL_SetWindowHitTest(g_window, emu_window_hit_test, nullptr);
    emu_install_frameless(g_window);

    SDL_Renderer* renderer = SDL_CreateRenderer(g_window, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);
    if (!renderer) return false;
    g_renderer = renderer;
    {
        int di = SDL_GetWindowDisplayIndex(g_window);
        float ddpi = 96.0f, hdpi = 96.0f, vdpi = 96.0f;
        if (di >= 0 && SDL_GetDisplayDPI(di, &ddpi, &hdpi, &vdpi) == 0 && ddpi > 0)
            g_ui_scale = ddpi / 96.0f;
        if (g_ui_scale < 1.0f) g_ui_scale = 1.0f;
    }
    if (g_vc->init(renderer) != 0) {
        SDL_DestroyRenderer(renderer);
        SDL_DestroyWindow(g_window);
        SDL_Quit();
        return false;
    }
    emu_clamp_color_depth(g_vc);
    if (g_vc->set_color_depth) g_vc->set_color_depth(g_color_depth);

    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGui::GetStyle().HoverDelayNormal = 1.5f;
    emu_apply_theme(g_theme);

    ImGui_ImplSDL2_InitForSDLRenderer(g_window, renderer);
    ImGui_ImplSDLRenderer2_Init(renderer);

    // Load a font with Cyrillic / Latin-1 coverage for non-English languages.
    emu_rebuild_ui_font();
    g_font_reload = false;

    emu_logo_init(renderer);
    SDL_ShowWindow(g_window);

    *out_window = g_window;
    *out_renderer = renderer;
    return true;
}

bool emulator_switch_cpu(Cpu* cpu, const CpuBackend* new_backend, std::vector<uint8_t>& memory, std::vector<uint8_t>& vram) {
    if (!new_backend || !g_window) return false;

    // Preserve disk image paths across reinit.
    char saved_disk_paths[DISK_MAX_DRIVES][MAX_PATH] = {0};
    for (int i = 0; i < DISK_MAX_DRIVES; i++) {
        if (cpu->disk_drives[i].image_path[0]) {
            strncpy(saved_disk_paths[i], cpu->disk_drives[i].image_path, sizeof(saved_disk_paths[i]) - 1);
        }
    }
    disk_free_image(cpu);

    size_t ram_kb = g_desired_ram_kb ? g_desired_ram_kb : (new_backend->mem_size_default / 1024);
    size_t vram_kb = g_desired_vram_kb ? g_desired_vram_kb : (new_backend->vram_size_default / 1024);
    const size_t max_kb = CPU_MAX_MEM_SIZE / 1024;  // 4 GB limit
    if (ram_kb > max_kb) ram_kb = max_kb;
    if (vram_kb > max_kb) vram_kb = max_kb;
    memory.assign(ram_kb * 1024, 0);
    vram.assign(vram_kb * 1024, 0);

    // cpu_init() clears the whole Cpu struct, so free the heap state that the
    // timer and the old backend own. pit_data would otherwise leak and the
    // timer would stop after a CPU switch.
    pit_shutdown(cpu);
    free(cpu->backend_data);
    cpu->backend_data = nullptr;

    cpu_init(cpu, new_backend, memory.data(), memory.size(), vram.data(), vram.size());
    pit_init(cpu);
    cpu->update_term_res = (g_vc && g_vc->update_term_res) ? g_vc->update_term_res : NULL;
    g_current_backend = new_backend;
    discord_rpc_set_details(new_backend->description);

    for (int i = 0; i < DISK_MAX_DRIVES; i++) {
        if (saved_disk_paths[i][0]) {
            snprintf(cpu->disk_drives[i].image_path,
                    sizeof(cpu->disk_drives[i].image_path),
                    "%s", saved_disk_paths[i]);
        }
    }

    char title[512];
    snprintf(title, sizeof(title), "%s - %s", new_backend->name, g_vc ? g_vc->name : "no-vc");
    SDL_SetWindowTitle(g_window, title);
    return true;
}

bool emulator_switch_vc(Cpu* cpu, const VideoCard* new_vc, SDL_Renderer* renderer) {
    if (!new_vc || !renderer) return false;
    if (g_vc) g_vc->shutdown();
    g_vc = new_vc;
    emu_clamp_color_depth(g_vc);
    if (g_vc->init(renderer) != 0) {
        g_vc = nullptr;
        return false;
    }
    if (g_vc->set_color_depth) g_vc->set_color_depth(g_color_depth);
    cpu->screen_dirty = true;
    cpu->update_term_res = (g_vc && g_vc->update_term_res) ? g_vc->update_term_res : NULL;
    if (g_window) {
        char title[512];
        snprintf(title, sizeof(title), "%s - %s", g_current_backend ? g_current_backend->name : "cpu", g_vc->name);
        SDL_SetWindowTitle(g_window, title);
    }
    if (cpu->backend) {
        cpu_set_reg(cpu, cpu->backend->pc_register, 0x00000000);
    }
    cpu->halted = false;
    return true;
}

#define STATE_MAGIC   "IPSTATE"
#define STATE_VERSION 2

static bool save_machine_state(Cpu* cpu, const char* filename) {
    FILE* f = fopen(filename, "wb");
    if (!f) return false;

    bool ok = true;
    const char* backend_name = cpu->backend ? cpu->backend->name : "";
    uint32_t backend_name_len = (uint32_t)strlen(backend_name);
    uint32_t backend_state_size = cpu->backend ? (uint32_t)cpu->backend->state_size : 0;
    uint32_t ram_size = (uint32_t)cpu->mem_size;
    uint32_t pit_size = (uint32_t)pit_state_size();
    uint32_t mode_addr = 0x0002001A;
    uint8_t video_mode = (mode_addr < cpu->mem_size) ? cpu->mem[mode_addr] : 0x00;

    ok = ok && fwrite(STATE_MAGIC, 1, 8, f) == 8;
    uint32_t version = STATE_VERSION;
    ok = ok && fwrite(&version, sizeof(version), 1, f) == 1;
    ok = ok && fwrite(&backend_name_len, sizeof(backend_name_len), 1, f) == 1;
    ok = ok && fwrite(backend_name, 1, backend_name_len, f) == backend_name_len;
    ok = ok && fwrite(&backend_state_size, sizeof(backend_state_size), 1, f) == 1;
    ok = ok && fwrite(&ram_size, sizeof(ram_size), 1, f) == 1;
    ok = ok && fwrite(&pit_size, sizeof(pit_size), 1, f) == 1;

    // RAM
    if (cpu->mem && ram_size > 0) {
        ok = ok && fwrite(cpu->mem, 1, ram_size, f) == ram_size;
    }
    // Backend state
    if (cpu->backend_data && backend_state_size > 0) {
        ok = ok && fwrite(cpu->backend_data, 1, backend_state_size, f) == backend_state_size;
    }
    // CPU common state
    ok = ok && fwrite(&cpu->halted, sizeof(cpu->halted), 1, f) == 1;
    ok = ok && fwrite(&cpu->irq_enabled, sizeof(cpu->irq_enabled), 1, f) == 1;
    ok = ok && fwrite(&cpu->screen_dirty, sizeof(cpu->screen_dirty), 1, f) == 1;
    ok = ok && fwrite(&cpu->term_cursor_x, sizeof(cpu->term_cursor_x), 1, f) == 1;
    ok = ok && fwrite(&cpu->term_cursor_y, sizeof(cpu->term_cursor_y), 1, f) == 1;
    ok = ok && fwrite(&cpu->term_attr, sizeof(cpu->term_attr), 1, f) == 1;
    ok = ok && fwrite(&cpu->kbd_buffer_len, sizeof(cpu->kbd_buffer_len), 1, f) == 1;
    ok = ok && fwrite(&cpu->kbd_buffer_pos, sizeof(cpu->kbd_buffer_pos), 1, f) == 1;
    ok = ok && fwrite(&cpu->kbd_irq_pending, sizeof(cpu->kbd_irq_pending), 1, f) == 1;
    ok = ok && fwrite(cpu->kbd_buffer, 1, sizeof(cpu->kbd_buffer), f) == sizeof(cpu->kbd_buffer);
    ok = ok && fwrite(&cpu->mouse_x, sizeof(cpu->mouse_x), 1, f) == 1;
    ok = ok && fwrite(&cpu->mouse_y, sizeof(cpu->mouse_y), 1, f) == 1;
    ok = ok && fwrite(&cpu->mouse_delta_x, sizeof(cpu->mouse_delta_x), 1, f) == 1;
    ok = ok && fwrite(&cpu->mouse_delta_y, sizeof(cpu->mouse_delta_y), 1, f) == 1;
    ok = ok && fwrite(&cpu->mouse_sens, sizeof(cpu->mouse_sens), 1, f) == 1;
    ok = ok && fwrite(&cpu->mouse_buttons, sizeof(cpu->mouse_buttons), 1, f) == 1;
    ok = ok && fwrite(&cpu->mouse_irq_pending, sizeof(cpu->mouse_irq_pending), 1, f) == 1;
    ok = ok && fwrite(&cpu->disk_current_drive, sizeof(cpu->disk_current_drive), 1, f) == 1;
    ok = ok && fwrite(&cpu->devclass_selected, sizeof(cpu->devclass_selected), 1, f) == 1;
    ok = ok && fwrite(&video_mode, sizeof(video_mode), 1, f) == 1;

    // Disk image paths
    for (int i = 0; i < DISK_MAX_DRIVES; i++) {
        uint32_t len = (uint32_t)strlen(cpu->disk_drives[i].image_path);
        ok = ok && fwrite(&len, sizeof(len), 1, f) == 1;
        if (len > 0) {
            ok = ok && fwrite(cpu->disk_drives[i].image_path, 1, len, f) == len;
        }
    }

    // PIT state
    if (pit_size > 0 && cpu->pit_data) {
        std::vector<uint8_t> pit_buf(pit_size);
        pit_save_state(cpu, pit_buf.data());
        ok = ok && fwrite(pit_buf.data(), 1, pit_size, f) == pit_size;
    }

    fclose(f);
    return ok;
}

static bool load_machine_state(Cpu* cpu, const char* filename, std::vector<uint8_t>& memory) {
    (void)memory;
    FILE* f = fopen(filename, "rb");
    if (!f) return false;

    char magic[8] = {0};
    if (fread(magic, 1, 8, f) != 8 || strncmp(magic, STATE_MAGIC, 7) != 0) {
        fclose(f);
        return false;
    }

    uint32_t version = 0;
    uint32_t backend_name_len = 0;
    uint32_t backend_state_size = 0;
    uint32_t ram_size = 0;
    uint32_t pit_size = 0;
    if (fread(&version, sizeof(version), 1, f) != 1 || version != STATE_VERSION ||
        fread(&backend_name_len, sizeof(backend_name_len), 1, f) != 1 || backend_name_len >= 256 ||
        fread(&backend_state_size, sizeof(backend_state_size), 1, f) != 1 ||
        fread(&ram_size, sizeof(ram_size), 1, f) != 1 ||
        fread(&pit_size, sizeof(pit_size), 1, f) != 1) {
        fclose(f);
        return false;
    }

    char backend_name[256] = {0};
    if (fread(backend_name, 1, backend_name_len, f) != backend_name_len) {
        fclose(f);
        return false;
    }

    if (!cpu->backend || strcmp(cpu->backend->name, backend_name) != 0) {
        fclose(f);
        return false;
    }

    bool ok = true;
    // RAM
    if (ram_size > 0 && ram_size <= cpu->mem_size && cpu->mem) {
        ok = ok && fread(cpu->mem, 1, ram_size, f) == ram_size;
    } else {
        ok = false;
    }
    // Backend state
    if (backend_state_size > 0 && backend_state_size <= cpu->backend->state_size && cpu->backend_data) {
        ok = ok && fread(cpu->backend_data, 1, backend_state_size, f) == backend_state_size;
    } else if (backend_state_size != 0) {
        ok = false;
    }

    uint8_t video_mode = 0;
    // CPU common state
    ok = ok && fread(&cpu->halted, sizeof(cpu->halted), 1, f) == 1;
    ok = ok && fread(&cpu->irq_enabled, sizeof(cpu->irq_enabled), 1, f) == 1;
    ok = ok && fread(&cpu->screen_dirty, sizeof(cpu->screen_dirty), 1, f) == 1;
    ok = ok && fread(&cpu->term_cursor_x, sizeof(cpu->term_cursor_x), 1, f) == 1;
    ok = ok && fread(&cpu->term_cursor_y, sizeof(cpu->term_cursor_y), 1, f) == 1;
    ok = ok && fread(&cpu->term_attr, sizeof(cpu->term_attr), 1, f) == 1;
    ok = ok && fread(&cpu->kbd_buffer_len, sizeof(cpu->kbd_buffer_len), 1, f) == 1;
    ok = ok && fread(&cpu->kbd_buffer_pos, sizeof(cpu->kbd_buffer_pos), 1, f) == 1;
    ok = ok && fread(&cpu->kbd_irq_pending, sizeof(cpu->kbd_irq_pending), 1, f) == 1;
    ok = ok && fread(cpu->kbd_buffer, 1, sizeof(cpu->kbd_buffer), f) == sizeof(cpu->kbd_buffer);
    ok = ok && fread(&cpu->mouse_x, sizeof(cpu->mouse_x), 1, f) == 1;
    ok = ok && fread(&cpu->mouse_y, sizeof(cpu->mouse_y), 1, f) == 1;
    ok = ok && fread(&cpu->mouse_delta_x, sizeof(cpu->mouse_delta_x), 1, f) == 1;
    ok = ok && fread(&cpu->mouse_delta_y, sizeof(cpu->mouse_delta_y), 1, f) == 1;
    ok = ok && fread(&cpu->mouse_sens, sizeof(cpu->mouse_sens), 1, f) == 1;
    ok = ok && fread(&cpu->mouse_buttons, sizeof(cpu->mouse_buttons), 1, f) == 1;
    ok = ok && fread(&cpu->mouse_irq_pending, sizeof(cpu->mouse_irq_pending), 1, f) == 1;
    ok = ok && fread(&cpu->disk_current_drive, sizeof(cpu->disk_current_drive), 1, f) == 1;
    ok = ok && fread(&cpu->devclass_selected, sizeof(cpu->devclass_selected), 1, f) == 1;
    ok = ok && fread(&video_mode, sizeof(video_mode), 1, f) == 1;

    // Disk image paths
    for (int i = 0; i < DISK_MAX_DRIVES && ok; i++) {
        uint32_t len = 0;
        ok = ok && fread(&len, sizeof(len), 1, f) == 1;
        if (len >= sizeof(cpu->disk_drives[i].image_path)) {
            ok = false;
            break;
        }
        cpu->disk_drives[i].image_path[0] = '\0';
        if (len > 0) {
            ok = ok && fread(cpu->disk_drives[i].image_path, 1, len, f) == len;
            cpu->disk_drives[i].image_path[len] = '\0';
        }
    }

    // PIT state
    if (pit_size > 0 && pit_size == pit_state_size() && cpu->pit_data) {
        std::vector<uint8_t> pit_buf(pit_size);
        ok = ok && fread(pit_buf.data(), 1, pit_size, f) == pit_size;
        if (ok) pit_load_state(cpu, pit_buf.data());
    } else if (pit_size != 0) {
        ok = false;
    }

    fclose(f);

    if (ok) {
        uint32_t mode_addr = 0x0002001A;
        if (mode_addr < cpu->mem_size) {
            cpu->mem[mode_addr] = video_mode;
        }
        cpu->screen_dirty = true;
    }
    return ok;
}

// -----------------------------------------------------------------------------
// BIOS browser
// -----------------------------------------------------------------------------

static bool path_is_directory(const std::string& path) {
    DWORD attrs = GetFileAttributesA(path.c_str());
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY);
}

static bool has_bin_extension(const std::string& name) {
    if (name.size() < 5) return false;
    std::string ext = name.substr(name.size() - 4);
    for (char& ch : ext) ch = (char)tolower((unsigned char)ch);
    return ext == ".bin";
}

static std::string find_bios_root() {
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

static void scan_bios_recursive(const std::string& dir, const std::string& model,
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

static void rescan_bios_files() {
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

static bool load_bios_file(Cpu* cpu, std::vector<uint8_t>& memory,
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

static void render_bios_tab(Cpu* cpu, std::vector<uint8_t>& memory,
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

// -----------------------------------------------------------------------------
//  Custom window title bar (issue #26)
//
//  The native Windows title bar is removed (SDL_WINDOW_BORDERLESS) and drawn
//  with Dear ImGui instead, so its color follows the selected theme.
// -----------------------------------------------------------------------------
static const float EMU_TITLEBAR_HEIGHT = 32.0f;

static bool emu_window_is_maximized() {
    return g_window && (SDL_GetWindowFlags(g_window) & SDL_WINDOW_MAXIMIZED) != 0;
}

static void emu_window_minimize() {
    if (g_window) SDL_MinimizeWindow(g_window);
}

static void emu_set_scale_mode(bool on) {
    if (on == g_scale_mode) return;
    g_scale_mode = on;
    if (!g_window) return;
    if (SDL_SetWindowFullscreen(g_window, on ? SDL_WINDOW_FULLSCREEN_DESKTOP : 0) != 0) {
        fprintf(stderr, "[WARN] Fullscreen toggle failed: %s\n", SDL_GetError());
    }
}

static void emu_window_toggle_maximize() {
    if (!g_window) return;
    if (emu_window_is_maximized()) SDL_RestoreWindow(g_window);
    else SDL_MaximizeWindow(g_window);
}

static void emu_window_close() {
    SDL_Event e;
    SDL_zero(e);
    e.type = SDL_QUIT;
    SDL_PushEvent(&e);
}

// Move a borderless window with the mouse. The drag uses the global mouse
// position and a fixed offset, not per-frame mouse deltas: mouse deltas are
// relative to the moving window and made it shake.
static bool g_window_dragging = false;
static bool g_drag_armed = false;
static bool g_drag_lock  = false;
static int  g_drag_offset_x = 0;
static int  g_drag_offset_y = 0;

static void emu_window_drag_begin(void) {
    if (!g_window) return;

    int mx = 0, my = 0;
    SDL_GetGlobalMouseState(&mx, &my);

    // A drag on a maximized window first restores it and keeps the title bar
    // under the cursor (like Windows does).
    if (emu_window_is_maximized()) {
        int w = 0, h = 0;
        SDL_GetWindowSize(g_window, &w, &h);
        SDL_RestoreWindow(g_window);
        SDL_SetWindowPosition(g_window, mx - w / 2, my - (int)(EMU_TITLEBAR_HEIGHT * 0.5f));
    }

    int wx = 0, wy = 0;
    SDL_GetWindowPosition(g_window, &wx, &wy);

    // If the window is still clamped to the screen, keep the cursor inside
    // the title bar so the window does not jump on the first move.
    int offset_x = mx - wx;
    int offset_y = my - wy;
    if (offset_x < 0 || offset_x > 10000) offset_x = 100;
    if (offset_y < 0 || offset_y > (int)EMU_TITLEBAR_HEIGHT) offset_y = (int)(EMU_TITLEBAR_HEIGHT * 0.5f);

    g_drag_offset_x = offset_x;
    g_drag_offset_y = offset_y;
    g_window_dragging = true;
}

static void emu_window_drag_update(void) {
    if (!g_window || !g_window_dragging) return;

    int mx = 0, my = 0;
    SDL_GetGlobalMouseState(&mx, &my);

    int wx = 0, wy = 0;
    SDL_GetWindowPosition(g_window, &wx, &wy);
    int nx = mx - g_drag_offset_x;
    int ny = my - g_drag_offset_y;
    if (nx != wx || ny != wy) {
        SDL_SetWindowPosition(g_window, nx, ny);
    }
}

// Resize the borderless window from its edges (SDL forwards this to WM_NCHITTEST).
static SDL_HitTestResult SDLCALL emu_window_hit_test(SDL_Window* win,
                                                     const SDL_Point* area,
                                                     void* data) {
    (void)data;
    if (!win || !area) return SDL_HITTEST_NORMAL;

    Uint32 flags = SDL_GetWindowFlags(win);
    if (flags & (SDL_WINDOW_MAXIMIZED | SDL_WINDOW_FULLSCREEN)) {
        return SDL_HITTEST_NORMAL;
    }

    int w = 0, h = 0;
    SDL_GetWindowSize(win, &w, &h);
    const int border = 5;
    bool left = area->x < border;
    bool right = area->x >= w - border;
    bool top = area->y < border;
    bool bottom = area->y >= h - border;

    if (top && left) return SDL_HITTEST_RESIZE_TOPLEFT;
    if (top && right) return SDL_HITTEST_RESIZE_TOPRIGHT;
    if (bottom && left) return SDL_HITTEST_RESIZE_BOTTOMLEFT;
    if (bottom && right) return SDL_HITTEST_RESIZE_BOTTOMRIGHT;
    if (left) return SDL_HITTEST_RESIZE_LEFT;
    if (right) return SDL_HITTEST_RESIZE_RIGHT;
    if (top) return SDL_HITTEST_RESIZE_TOP;
    if (bottom) return SDL_HITTEST_RESIZE_BOTTOM;
    return SDL_HITTEST_NORMAL;
}

static ImVec4 emu_titlebar_bg() {
    return (g_theme == EMU_THEME_DARK) ? ImVec4(0.137f, 0.137f, 0.141f, 1.0f)
                                       : ImVec4(0.902f, 0.902f, 0.902f, 1.0f);
}

static ImU32 emu_titlebar_text_color() {
    return ImGui::GetColorU32((g_theme == EMU_THEME_DARK)
                                  ? ImVec4(0.80f, 0.80f, 0.80f, 1.0f)
                                  : ImVec4(0.12f, 0.12f, 0.12f, 1.0f));
}

static ImU32 emu_titlebar_hover_color() {
    return (g_theme == EMU_THEME_DARK) ? IM_COL32(255, 255, 255, 28)
                                       : IM_COL32(0, 0, 0, 28);
}

// kind: 0 = minimize, 1 = maximize, 2 = close, 3 = restore.
static bool emu_titlebar_button(const char* id, float x, float w, float h, int kind) {
    ImGui::SetCursorPos(ImVec2(x, 0.0f));
    bool pressed = ImGui::InvisibleButton(id, ImVec2(w, h));
    bool hovered = ImGui::IsItemHovered();

    ImDrawList* dl = ImGui::GetWindowDrawList();
    ImVec2 p0 = ImGui::GetItemRectMin();
    ImVec2 p1 = ImGui::GetItemRectMax();
    bool close = (kind == 2);

    if (hovered) {
        dl->AddRectFilled(p0, p1, close ? IM_COL32(232, 17, 35, 255)
                                        : emu_titlebar_hover_color());
    }

    ImU32 fg = (close && hovered) ? IM_COL32(255, 255, 255, 255)
                                  : emu_titlebar_text_color();
    float cx = (p0.x + p1.x) * 0.5f;
    float cy = (p0.y + p1.y) * 0.5f;
    const float s = 5.0f;

    if (kind == 0) {
        dl->AddLine(ImVec2(cx - s, cy), ImVec2(cx + s, cy), fg, 1.0f);
    } else if (kind == 1) {
        dl->AddRect(ImVec2(cx - s, cy - s), ImVec2(cx + s, cy + s), fg, 0.0f, 0, 1.0f);
    } else if (kind == 3) {
        dl->AddRect(ImVec2(cx - s, cy - s + 2.0f), ImVec2(cx + s - 2.0f, cy + s),
                    fg, 0.0f, 0, 1.0f);
        dl->AddLine(ImVec2(cx - s + 2.0f, cy - s), ImVec2(cx + s, cy - s), fg, 1.0f);
        dl->AddLine(ImVec2(cx + s, cy - s), ImVec2(cx + s, cy + s - 2.0f), fg, 1.0f);
    } else {
        dl->AddLine(ImVec2(cx - s, cy - s), ImVec2(cx + s, cy + s), fg, 1.0f);
        dl->AddLine(ImVec2(cx - s, cy + s), ImVec2(cx + s, cy - s), fg, 1.0f);
    }
    return pressed;
}

static void emu_render_titlebar(void) {
    if (!g_window) return;
    ImGuiIO& io = ImGui::GetIO();
    const float bar_h = EMU_TITLEBAR_HEIGHT;
    const float btn_w = 46.0f;

    ImGui::SetNextWindowPos(ImVec2(0.0f, 0.0f));
    ImGui::SetNextWindowSize(ImVec2(io.DisplaySize.x, bar_h));
    ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding, ImVec2(0.0f, 0.0f));
    ImGui::PushStyleVar(ImGuiStyleVar_WindowBorderSize, 0.0f);
    ImGui::PushStyleColor(ImGuiCol_WindowBg, emu_titlebar_bg());
    ImGui::Begin("##ISTTitleBar", nullptr,
                 ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove |
                 ImGuiWindowFlags_NoSavedSettings | ImGuiWindowFlags_NoBringToFrontOnFocus |
                 ImGuiWindowFlags_NoScrollbar | ImGuiWindowFlags_NoScrollWithMouse);

    // Drag area (the window buttons are drawn on top of it).
    const float buttons_w = btn_w * 3.0f;
    const float drag_w = (io.DisplaySize.x - buttons_w > 0.0f)
                             ? (io.DisplaySize.x - buttons_w) : 0.0f;
    ImGui::InvisibleButton("##titlebar_drag", ImVec2(drag_w, bar_h));
    const bool bar_hovered = ImGui::IsItemHovered();
    const bool bar_active  = ImGui::IsItemActive();

    if (bar_hovered && ImGui::IsMouseDoubleClicked(ImGuiMouseButton_Left)) {
        emu_window_toggle_maximize();
        g_window_dragging = false;
        g_drag_armed = false;
        g_drag_lock = true;
    }

    if (!ImGui::IsMouseDown(ImGuiMouseButton_Left)) {
        g_window_dragging = false;
        g_drag_armed = false;
        g_drag_lock = false;
    } else {
        if (bar_active && !g_drag_lock && !g_drag_armed && !g_window_dragging)
            g_drag_armed = true;

        if (g_drag_armed && !g_window_dragging &&
            ImGui::IsMouseDragging(ImGuiMouseButton_Left, 4.0f)) {
            emu_window_drag_begin();
            g_drag_armed = false;
        }
        if (g_window_dragging) emu_window_drag_update();
    }

    // Logo and title text.
    ImDrawList* dl = ImGui::GetWindowDrawList();
    float x = 10.0f;
    if (g_logo_tex) {
        dl->AddImage((ImTextureID)(intptr_t)g_logo_tex, ImVec2(x, 8.0f), ImVec2(x + 16.0f, 24.0f));
        x += 22.0f;
    }
    char title[256];
    snprintf(title, sizeof(title), "IST Emulator - %s - %s",
             g_current_backend ? g_current_backend->name : "CPU",
             g_vc ? g_vc->name : "no-vc");
    dl->AddText(ImVec2(x, (bar_h - ImGui::GetFontSize()) * 0.5f),
                emu_titlebar_text_color(), title);

    // Window buttons.
    const float bx = io.DisplaySize.x - btn_w * 3.0f;
    if (emu_titlebar_button("##win_min", bx, btn_w, bar_h, 0)) emu_window_minimize();
    if (emu_titlebar_button("##win_max", bx + btn_w, btn_w, bar_h,
                            emu_window_is_maximized() ? 3 : 1))
        emu_window_toggle_maximize();
    if (emu_titlebar_button("##win_close", bx + btn_w * 2.0f, btn_w, bar_h, 2)) emu_window_close();

    ImGui::End();
    ImGui::PopStyleColor();
    ImGui::PopStyleVar(2);
}

static void emu_record_screen_rect(SDL_Renderer* renderer, ImVec2 p0, ImVec2 p1) {
    ImGuiIO& io = ImGui::GetIO();
    int out_w = 0, out_h = 0;
    if (!renderer ||
        SDL_GetRendererOutputSize(renderer, &out_w, &out_h) != 0 ||
        out_w <= 0 || out_h <= 0 ||
        io.DisplaySize.x <= 0.0f || io.DisplaySize.y <= 0.0f) {
        g_screen_rect = {0, 0, 0, 0};
        return;
    }

    float sx = (float)out_w / io.DisplaySize.x;
    float sy = (float)out_h / io.DisplaySize.y;

    int x = (int)(p0.x * sx + 0.5f);
    int y = (int)(p0.y * sy + 0.5f);
    int w = (int)((p1.x - p0.x) * sx + 0.5f);
    int h = (int)((p1.y - p0.y) * sy + 0.5f);

    if (w > 0 && h > 0) g_screen_rect = {x, y, w, h};
    else                g_screen_rect = {0, 0, 0, 0};
}

// Copy/save the frame that was just drawn (issue #15). Runs before
// SDL_RenderPresent(), while the back buffer still holds the picture.
static void emu_process_screenshot(SDL_Renderer* renderer) {
    if (g_screenshot_action == 0) return;
    const int action = g_screenshot_action;
    g_screenshot_action = 0;

    const SDL_Rect* crop =
        (g_scale_mode && g_display_4_3 && g_screen_rect.w > 0 && g_screen_rect.h > 0)
            ? &g_screen_rect
            : nullptr;

    char error[256] = "";
    bool ok;
    if (action == 1) {
        ok = screenshot_copy_to_clipboard(renderer, error, sizeof(error), crop);
        if (ok) emu_toast(tr("Screenshot copied to clipboard"));
    } else {
        ok = screenshot_save_png(renderer, g_screenshot_path, error, sizeof(error), crop);
        if (ok) {
            char text[600];
            snprintf(text, sizeof(text), tr("Screenshot saved: %s"), g_screenshot_path);
            emu_toast(text);
        }
    }
    if (!ok) {
        char text[600];
        snprintf(text, sizeof(text), tr("Screenshot failed: %s"), error);
        emu_toast(text);
    }
}

// Short-lived message in the bottom-right corner (screenshot result, ...).
static void emu_render_toast(void) {
    if (!g_toast_text[0] || SDL_GetTicks() > g_toast_until) return;
    ImGuiIO& io = ImGui::GetIO();
    ImGui::SetNextWindowPos(ImVec2(io.DisplaySize.x - 12.0f, io.DisplaySize.y - 12.0f),
                            ImGuiCond_Always, ImVec2(1.0f, 1.0f));
    ImGui::SetNextWindowBgAlpha(0.92f);
    if (ImGui::Begin("##toast", nullptr,
                     ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_AlwaysAutoResize |
                         ImGuiWindowFlags_NoSavedSettings | ImGuiWindowFlags_NoFocusOnAppearing |
                         ImGuiWindowFlags_NoNav | ImGuiWindowFlags_NoMove |
                         ImGuiWindowFlags_NoInputs)) {
        ImGui::TextUnformatted(g_toast_text);
    }
    ImGui::End();
}

// Height of the custom title bar plus the menu bar.
static float emu_chrome_height() {
    return EMU_TITLEBAR_HEIGHT + ImGui::GetFrameHeight();
}

// Fit the emulated screen into a box. With the 4:3 option enabled the image is
// letterboxed/pillarboxed to a 4:3 rectangle (like 86Box's "Force 4:3 aspect
// ratio"), so non-square modes such as 320x200 or 640x400 look correct.
static ImVec2 emu_screen_size(float box_w, float box_h) {
    if (box_w <= 0.0f || box_h <= 0.0f) return ImVec2(0.0f, 0.0f);
    if (!g_display_4_3) return ImVec2(box_w, box_h);

    const float target = 4.0f / 3.0f;
    float w = box_w;
    float h = box_w / target;
    if (h > box_h) {
        h = box_h;
        w = box_h * target;
    }
    return ImVec2(w, h);
}

static void emu_text_ellipsis(const char* text) {
    if (!text) text = "";
    const float avail = ImGui::GetContentRegionAvail().x;
    if (avail <= 0.0f) return;
    if (ImGui::CalcTextSize(text).x <= avail) {
        ImGui::TextUnformatted(text);
        return;
    }

    const float ell_w = ImGui::CalcTextSize("...").x;
    size_t len = strlen(text);
    while (len > 0) {
        do { len--; } while (len > 0 && ((unsigned char)text[len] & 0xC0) == 0x80);
        if (ImGui::CalcTextSize(text, text + len).x + ell_w <= avail) break;
    }

    char buf[512];
    if (len > sizeof(buf) - 4) {
        len = sizeof(buf) - 4;
        while (len > 0 && ((unsigned char)text[len] & 0xC0) == 0x80) len--;
    }
    memcpy(buf, text, len);
    memcpy(buf + len, "...", 4);
    ImGui::TextUnformatted(buf);
    if (ImGui::IsItemHovered(ImGuiHoveredFlags_DelayNormal))
        ImGui::SetTooltip("%s", text);
}

static void emu_live_resize_render(void) {
    if (g_lr_cpu && g_lr_renderer && g_lr_mem && g_lr_vram)
        emulator_render(g_lr_cpu, g_lr_renderer, *g_lr_mem, *g_lr_vram);
}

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
static char emu_key_ascii(SDL_Scancode sc, Uint16 mod) {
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
static uint8_t emu_key_scancode(SDL_Scancode sc) {
    return keymap_set1_from_scancode((int)sc);
}

// Refresh the KBD_MODIFIER latch from the current SDL modifier state.
static void emu_update_modifiers(Cpu* cpu, SDL_Event* e) {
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

void emulator_shutdown() {
    updater_shutdown();
    discord_rpc_shutdown();
    psg_audio_shutdown();

    if (g_logo_tex) {
        SDL_DestroyTexture(g_logo_tex);
        g_logo_tex = nullptr;
    }

    ImGui_ImplSDLRenderer2_Shutdown();
    ImGui_ImplSDL2_Shutdown();
    ImGui::DestroyContext();

    if (g_emu_hwnd && g_emu_old_wndproc) {
        SetWindowLongPtrA(g_emu_hwnd, GWLP_WNDPROC, (LONG_PTR)g_emu_old_wndproc);
        g_emu_hwnd = nullptr;
        g_emu_old_wndproc = nullptr;
    }
    SDL_Quit();
}
