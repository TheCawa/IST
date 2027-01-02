// ------------------------------------------------------------------------------
//          gui_theme.cpp - theme, fonts, helpers and logo
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------

#include "gui_internal.hpp"

// Translated labels change with the language, so their ImGui IDs would change
// too and windows/tabs would jump to a saved position of another language.
// The "###id" suffix gives a fixed ID; ImGui does not draw it.
const char* emu_tr_id(char* buf, size_t size, const char* english) {
    snprintf(buf, size, "%s###%s", tr(english), english);
    return buf;
}

bool emu_button(const char* label, float min_w) {
    const float text_w = ImGui::CalcTextSize(label, nullptr, true).x
                       + ImGui::GetStyle().FramePadding.x * 2.0f;
    const float w = (text_w > min_w) ? text_w : min_w;
    return ImGui::Button(label, ImVec2(w, 0.0f));
}

bool emu_find_exe_file(const char* relative, char* out, size_t out_size) {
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

bool emu_find_ui_font(char* out, size_t out_size) {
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

void emu_apply_theme(int theme);

void emu_rebuild_ui_font(void) {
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
void emu_open_url(const char* url) {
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
SDL_Texture* g_logo_tex = nullptr;

// Decode one RT_ICON image (32-bit DIB, bottom-up BGRA) to top-down RGBA.
bool emu_logo_load_rgba(int id, std::vector<unsigned char>& rgba, int& w, int& h) {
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

void emu_logo_init(SDL_Renderer* renderer) {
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

ImVec4 emu_success_color() {
    return (g_theme == EMU_THEME_DARK) ? ImVec4(0.36f, 0.78f, 0.36f, 1.0f)
                                       : ImVec4(0.15f, 0.45f, 0.15f, 1.0f);
}

// Red used for error messages.
ImVec4 emu_error_color() {
    return (g_theme == EMU_THEME_DARK) ? ImVec4(1.00f, 0.42f, 0.42f, 1.0f)
                                       : ImVec4(0.80f, 0.10f, 0.10f, 1.0f);
}

void emu_clamp_color_depth(const VideoCard* vc) {
    if (vc != &g_videocard_scva && g_color_depth == 65536) g_color_depth = 256;
}

// Apply the selected theme to the current ImGui context. Can be called at
// runtime: ImGui re-reads the style every frame.
void emu_apply_theme(int theme) {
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

