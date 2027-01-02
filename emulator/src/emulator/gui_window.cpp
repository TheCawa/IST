// ------------------------------------------------------------------------------
//          gui_window.cpp - frameless window, custom title bar, toast and screenshots
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------

#include "gui_internal.hpp"

LRESULT CALLBACK emu_frameless_wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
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

void emu_install_frameless(SDL_Window* window) {
    SDL_SysWMinfo wm;
    SDL_VERSION(&wm.version);
    if (!SDL_GetWindowWMInfo(window, &wm) || wm.subsystem != SDL_SYSWM_WINDOWS) return;
    HWND hwnd = wm.info.win.window; // в SDL2 поле .window (в SDL3 было бы .hwnd)
    g_emu_hwnd = hwnd;
    g_emu_old_wndproc = (WNDPROC)SetWindowLongPtrA(hwnd, GWLP_WNDPROC, (LONG_PTR)emu_frameless_wndproc);
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

// Screenshots (issue #15). 0 = none, 1 = copy to the clipboard, 2 = save PNG.
static int  g_screenshot_action = 0;
static char g_screenshot_path[MAX_PATH] = "";
static char g_toast_text[600] = "";
static Uint32 g_toast_until = 0;

// Short status message in the bottom-right corner of the window.
void emu_toast(const char* text) {
    snprintf(g_toast_text, sizeof(g_toast_text), "%s", text ? text : "");
    g_toast_until = SDL_GetTicks() + 3000;
}

void emu_screenshot_copy(void) {
    g_screenshot_action = 1;
}

void emu_screenshot_save(void) {
    char path[MAX_PATH] = "";
    if (!save_file_dialog(path, sizeof(path),
                          "PNG image (*.png)\0*.png\0All files (*.*)\0*.*\0",
                          tr("Save screenshot"), "png"))
        return;
    snprintf(g_screenshot_path, sizeof(g_screenshot_path), "%s", path);
    g_screenshot_action = 2;
}

// -----------------------------------------------------------------------------
//  Custom window title bar (issue #26)
//
//  The native Windows title bar is removed (SDL_WINDOW_BORDERLESS) and drawn
//  with Dear ImGui instead, so its color follows the selected theme.
// -----------------------------------------------------------------------------
extern const float EMU_TITLEBAR_HEIGHT = 32.0f;

bool emu_window_is_maximized() {
    return g_window && (SDL_GetWindowFlags(g_window) & SDL_WINDOW_MAXIMIZED) != 0;
}

void emu_window_minimize() {
    if (g_window) SDL_MinimizeWindow(g_window);
}

void emu_set_scale_mode(bool on) {
    if (on == g_scale_mode) return;
    g_scale_mode = on;
    if (!g_window) return;
    if (SDL_SetWindowFullscreen(g_window, on ? SDL_WINDOW_FULLSCREEN_DESKTOP : 0) != 0) {
        fprintf(stderr, "[WARN] Fullscreen toggle failed: %s\n", SDL_GetError());
    }
}

void emu_window_toggle_maximize() {
    if (!g_window) return;
    if (emu_window_is_maximized()) SDL_RestoreWindow(g_window);
    else SDL_MaximizeWindow(g_window);
}

void emu_window_close() {
    SDL_Event e;
    SDL_zero(e);
    e.type = SDL_QUIT;
    SDL_PushEvent(&e);
}

// Move a borderless window with the mouse. The drag uses the global mouse
// position and a fixed offset, not per-frame mouse deltas: mouse deltas are
// relative to the moving window and made it shake.
bool g_window_dragging = false;
bool g_drag_armed = false;
bool g_drag_lock  = false;
int  g_drag_offset_x = 0;
int  g_drag_offset_y = 0;

void emu_window_drag_begin(void) {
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

void emu_window_drag_update(void) {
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
SDL_HitTestResult SDLCALL emu_window_hit_test(SDL_Window* win,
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

ImVec4 emu_titlebar_bg() {
    return (g_theme == EMU_THEME_DARK) ? ImVec4(0.137f, 0.137f, 0.141f, 1.0f)
                                       : ImVec4(0.902f, 0.902f, 0.902f, 1.0f);
}

ImU32 emu_titlebar_text_color() {
    return ImGui::GetColorU32((g_theme == EMU_THEME_DARK)
                                  ? ImVec4(0.80f, 0.80f, 0.80f, 1.0f)
                                  : ImVec4(0.12f, 0.12f, 0.12f, 1.0f));
}

ImU32 emu_titlebar_hover_color() {
    return (g_theme == EMU_THEME_DARK) ? IM_COL32(255, 255, 255, 28)
                                       : IM_COL32(0, 0, 0, 28);
}

// kind: 0 = minimize, 1 = maximize, 2 = close, 3 = restore.
bool emu_titlebar_button(const char* id, float x, float w, float h, int kind) {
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

void emu_render_titlebar(void) {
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

void emu_record_screen_rect(SDL_Renderer* renderer, ImVec2 p0, ImVec2 p1) {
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
void emu_process_screenshot(SDL_Renderer* renderer) {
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
void emu_render_toast(void) {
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
float emu_chrome_height() {
    return EMU_TITLEBAR_HEIGHT + ImGui::GetFrameHeight();
}

// Fit the emulated screen into a box. With the 4:3 option enabled the image is
// letterboxed/pillarboxed to a 4:3 rectangle (like 86Box's "Force 4:3 aspect
// ratio"), so non-square modes such as 320x200 or 640x400 look correct.
ImVec2 emu_screen_size(float box_w, float box_h) {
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

void emu_text_ellipsis(const char* text) {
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

void emu_live_resize_render(void) {
    if (g_lr_cpu && g_lr_renderer && g_lr_mem && g_lr_vram)
        emulator_render(g_lr_cpu, g_lr_renderer, *g_lr_mem, *g_lr_vram);
}
