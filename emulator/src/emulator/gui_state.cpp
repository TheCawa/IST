// ------------------------------------------------------------------------------
//          gui_state.cpp - emulator state, lifecycle and input capture
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------

#include "gui_internal.hpp"
#include "fpu.h"

int g_display_width = 640;
int g_display_height = 400;
HWND    g_emu_hwnd = nullptr;
WNDPROC g_emu_old_wndproc = nullptr;
bool g_rendering = false;
Cpu* g_lr_cpu = nullptr;
SDL_Renderer* g_lr_renderer = nullptr;
std::vector<uint8_t>* g_lr_mem = nullptr;
std::vector<uint8_t>* g_lr_vram = nullptr;
void emu_live_resize_render(void);
uint32_t g_video_time_ms = 0;
uint32_t g_video_last_tick = 0;
SDL_Rect g_screen_rect = {0, 0, 0, 0};
float g_ui_scale = 1.0f;
extern "C" uint32_t emu_video_ticks(void) { return g_video_time_ms; }

// CPU frequency indicator state.
int g_steps_this_frame = 0;
int g_steps_last_second = 0;
int g_steps_accumulator = 0;
Uint32 g_steps_last_time = 0;

SDL_Window* g_window = nullptr;
SDL_Renderer* g_renderer = nullptr;
const VideoCard* g_vc = nullptr;
const CpuBackend* g_current_backend = nullptr;

// Display scale factor for the screen panel (like browser zoom).
float g_display_scale = 1.0f;

// PSG master volume in percent (SYSTEM menu slider).
int g_psg_volume = 100;

// Output options (GRAPHICS menu).
bool g_display_4_3 = false;   // letterbox/pillarbox the screen to 4:3
bool g_bilinear   = false;    // linear texture filtering (smoothing)

// "Open ROM..." state
char g_rom_path[MAX_PATH] = "";
char g_load_addr_buf[32] = "0x00060000";
bool g_open_load_popup = false;
bool g_open_about_popup = false;
char g_load_error[128] = "";

// "Open Disk Image..." state
char g_disk_path[MAX_PATH] = "";
int g_disk_drive_idx = 0;

// CPU control state
bool g_cpu_running = true;
bool g_step_requested = false;

// CPU speed settings
CpuSpeedMode g_cpu_speed_mode = CPU_SPEED_ADAPTIVE;
int g_cpu_fixed_steps = 50;
int g_cpu_max_steps = 100000;
int g_cpu_budget_ms = 10;

// RAM/VRAM sizes requested by the user (applied on Reset CPU / CPU switch).
size_t g_desired_ram_kb = 0;
size_t g_desired_vram_kb = 0;

// Video color depth: 4 = 16 colors, 8 = 256 colors (VGA).
int g_color_depth = 8;

int g_theme = EMU_THEME_LIGHT;

// Settings window (HELP > Preferences...).
bool g_open_settings = false;
bool g_open_updates = false;      // request to show the update window
bool g_updates_window = false;    // update window is open
bool g_discord_enabled = true;
int g_language = EMU_LANG_ENGLISH;      // Stored in emulator.cfg (#24)
bool g_check_updates = false;            // Check on start (#28)
bool g_font_reload = false;              // Rebuild the atlas after a language change

// Input capture state: when true, keyboard/mouse events go to the emulated CPU.
bool g_input_captured = false;
bool g_scale_mode = false;
void emu_set_scale_mode(bool on);
void emulator_reset_cpu(Cpu* cpu, std::vector<uint8_t>& memory, std::vector<uint8_t>& vram);

bool emulator_is_running() { return g_cpu_running; }
bool emulator_consume_step() {
    if (g_step_requested) {
        g_step_requested = false;
        return true;
    }
    return false;
}

bool emulator_is_input_captured(void) { return g_input_captured; }

void emulator_set_input_capture(bool capture) {
    g_input_captured = capture;
    if (g_window) {
        SDL_SetWindowGrab(g_window, capture ? SDL_TRUE : SDL_FALSE);
        SDL_SetRelativeMouseMode(capture ? SDL_TRUE : SDL_FALSE);
    }
    SDL_ShowCursor(capture ? SDL_DISABLE : SDL_ENABLE);
}

void emulator_capture_input(void) {
    emulator_set_input_capture(true);
}

void emulator_release_input(void) {
    emulator_set_input_capture(false);
}

bool emulator_handle_host_hotkeys(Cpu* cpu, SDL_Event* e) {
    if (!cpu || !e) return false;
    if (e->type != SDL_KEYDOWN || e->key.repeat) return false;

    // Screenshots also work while the emulated machine has input capture,
    // because ImGui does not receive key events in that mode.
    // In captured mode Ctrl+F12 saves a screenshot. A plain F12 goes to the
    // emulated keyboard, so the guest can read it from KBD_SCANCODE (#43).
    if (g_input_captured && e->key.keysym.scancode == SDL_SCANCODE_F12 &&
        (e->key.keysym.mod & KMOD_CTRL)) {
        emu_screenshot_save();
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

void emulator_reset_cpu(Cpu* cpu, std::vector<uint8_t>& memory, std::vector<uint8_t>& vram) {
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


// -----------------------------------------------------------------------------
// Machine save state (full snapshot).
//
// A state file stores every piece of emulated machine state: CPU registers
// (backend block), RAM, VRAM, all common CPU/device registers, the PIT, the PSG
// (registers and generator counters), the FPU and the disk controller state
// (including the sector buffer and the image path of every drive). The host
// clock (RTC) and GUI settings are not part of the machine state.
//
// File layout (little-endian, same build):
//   magic[8] "IPSTATE\0", u32 version, u32 backend_name_len, backend_name,
//   u32 backend_state_size, u32 ram_size, u32 vram_size, u32 pit_size,
//   u32 psg_size, u32 fpu_size, MachineScalars, DiskDriveState[4],
//   backend state, RAM, VRAM, PIT, PSG, FPU.
// -----------------------------------------------------------------------------
#define STATE_MAGIC   "IPSTATE"
#define STATE_VERSION 3
#define STATE_DISK_PATH_LEN 512

// All scalar CPU fields that are not pointers or per-device buffers. Saved as
// one fixed-size block so the file layout has a predictable size.
typedef struct {
    uint8_t  halted;
    uint8_t  irq_enabled;
    uint8_t  screen_dirty;
    uint8_t  gui_mode;
    uint8_t  term_needs_newline;
    uint8_t  term_cursor_x;
    uint8_t  term_cursor_y;
    uint8_t  term_cursor_visible;
    uint8_t  term_scroll_enabled;
    uint32_t term_buffer;
    uint32_t term_attr;
    uint32_t term_res_x;
    uint32_t term_res_y;
    uint32_t term_pos_x;
    uint32_t term_pos_y;
    char     kbd_buffer[256];
    int32_t  kbd_buffer_len;
    int32_t  kbd_buffer_pos;
    uint8_t  kbd_irq_pending;
    uint8_t  kbd_scancodes[256];
    uint8_t  kbd_modifiers;
    uint8_t  kbd_tab_down;
    int32_t  mouse_x;
    int32_t  mouse_y;
    int32_t  mouse_delta_x;
    int32_t  mouse_delta_y;
    uint32_t mouse_sens;
    uint8_t  mouse_buttons;
    uint8_t  mouse_irq_pending;
    uint8_t  disk_current_drive;
    int32_t  devclass_selected;
    uint32_t rng_state;
    uint32_t vc_charmap_base;
    uint32_t vc_charmap_base88;
    uint32_t vc_charmap_base816;
    uint32_t vc_char_res;
    uint8_t  vc_status;
    uint32_t bios_error_code;
} MachineScalars;

// Per-drive disk controller state (all fields except the image_data pointer).
typedef struct {
    char     image_path[STATE_DISK_PATH_LEN];
    uint32_t lba;
    uint32_t buffer;
    uint32_t count;
    uint32_t status;
    uint32_t ctrl;
    uint32_t buffer_offset;
    uint32_t din_shadow;
    uint8_t  sector_buffer[DISK_SECTOR_SIZE];
} DiskDriveState;

static void state_collect_scalars(const Cpu* cpu, MachineScalars* s) {
    memset(s, 0, sizeof(*s));
    s->halted = cpu->halted ? 1 : 0;
    s->irq_enabled = cpu->irq_enabled ? 1 : 0;
    s->screen_dirty = cpu->screen_dirty ? 1 : 0;
    s->gui_mode = cpu->gui_mode ? 1 : 0;
    s->term_needs_newline = cpu->term_needs_newline ? 1 : 0;
    s->term_cursor_x = cpu->term_cursor_x;
    s->term_cursor_y = cpu->term_cursor_y;
    s->term_cursor_visible = cpu->term_cursor_visible ? 1 : 0;
    s->term_scroll_enabled = cpu->term_scroll_enabled ? 1 : 0;
    s->term_buffer = cpu->term_buffer;
    s->term_attr = cpu->term_attr;
    s->term_res_x = cpu->term_res_x;
    s->term_res_y = cpu->term_res_y;
    s->term_pos_x = cpu->term_pos_x;
    s->term_pos_y = cpu->term_pos_y;
    memcpy(s->kbd_buffer, cpu->kbd_buffer, sizeof(s->kbd_buffer));
    s->kbd_buffer_len = cpu->kbd_buffer_len;
    s->kbd_buffer_pos = cpu->kbd_buffer_pos;
    s->kbd_irq_pending = cpu->kbd_irq_pending ? 1 : 0;
    memcpy(s->kbd_scancodes, cpu->kbd_scancodes, sizeof(s->kbd_scancodes));
    s->kbd_modifiers = cpu->kbd_modifiers;
    s->kbd_tab_down = cpu->kbd_tab_down ? 1 : 0;
    s->mouse_x = cpu->mouse_x;
    s->mouse_y = cpu->mouse_y;
    s->mouse_delta_x = cpu->mouse_delta_x;
    s->mouse_delta_y = cpu->mouse_delta_y;
    s->mouse_sens = cpu->mouse_sens;
    s->mouse_buttons = cpu->mouse_buttons;
    s->mouse_irq_pending = cpu->mouse_irq_pending ? 1 : 0;
    s->disk_current_drive = cpu->disk_current_drive;
    s->devclass_selected = cpu->devclass_selected;
    s->rng_state = cpu->rng_state;
    s->vc_charmap_base = cpu->vc_charmap_base;
    s->vc_charmap_base88 = cpu->vc_charmap_base88;
    s->vc_charmap_base816 = cpu->vc_charmap_base816;
    s->vc_char_res = cpu->vc_char_res;
    s->vc_status = cpu->vc_status;
    s->bios_error_code = cpu->bios_error_code;
}

static void state_apply_scalars(Cpu* cpu, const MachineScalars* s) {
    cpu->halted = s->halted != 0;
    cpu->irq_enabled = s->irq_enabled != 0;
    cpu->screen_dirty = s->screen_dirty != 0;
    cpu->gui_mode = s->gui_mode != 0;
    cpu->term_needs_newline = s->term_needs_newline != 0;
    cpu->term_cursor_x = s->term_cursor_x;
    cpu->term_cursor_y = s->term_cursor_y;
    cpu->term_cursor_visible = s->term_cursor_visible != 0;
    cpu->term_scroll_enabled = s->term_scroll_enabled != 0;
    cpu->term_buffer = s->term_buffer;
    cpu->term_attr = s->term_attr;
    cpu->term_res_x = s->term_res_x;
    cpu->term_res_y = s->term_res_y;
    cpu->term_pos_x = s->term_pos_x;
    cpu->term_pos_y = s->term_pos_y;
    memcpy(cpu->kbd_buffer, s->kbd_buffer, sizeof(cpu->kbd_buffer));
    cpu->kbd_buffer_len = s->kbd_buffer_len;
    cpu->kbd_buffer_pos = s->kbd_buffer_pos;
    cpu->kbd_irq_pending = s->kbd_irq_pending != 0;
    memcpy(cpu->kbd_scancodes, s->kbd_scancodes, sizeof(cpu->kbd_scancodes));
    cpu->kbd_modifiers = s->kbd_modifiers;
    cpu->kbd_tab_down = s->kbd_tab_down != 0;
    cpu->mouse_x = s->mouse_x;
    cpu->mouse_y = s->mouse_y;
    cpu->mouse_delta_x = s->mouse_delta_x;
    cpu->mouse_delta_y = s->mouse_delta_y;
    cpu->mouse_sens = s->mouse_sens;
    cpu->mouse_buttons = s->mouse_buttons;
    cpu->mouse_irq_pending = s->mouse_irq_pending != 0;
    cpu->disk_current_drive = s->disk_current_drive;
    cpu->devclass_selected = s->devclass_selected;
    cpu->rng_state = s->rng_state;
    cpu->vc_charmap_base = s->vc_charmap_base;
    cpu->vc_charmap_base88 = s->vc_charmap_base88;
    cpu->vc_charmap_base816 = s->vc_charmap_base816;
    cpu->vc_char_res = s->vc_char_res;
    cpu->vc_status = s->vc_status;
    cpu->bios_error_code = s->bios_error_code;
}

static bool state_file_size(FILE* f, uint64_t* out_size) {
#ifdef _WIN32
    if (_fseeki64(f, 0, SEEK_END) != 0) return false;
    __int64 sz = _ftelli64(f);
    if (sz < 0) return false;
    *out_size = (uint64_t)sz;
    return _fseeki64(f, 0, SEEK_SET) == 0;
#else
    if (fseeko(f, 0, SEEK_END) != 0) return false;
    off_t sz = ftello(f);
    if (sz < 0) return false;
    *out_size = (uint64_t)sz;
    return fseeko(f, 0, SEEK_SET) == 0;
#endif
}

bool save_machine_state(Cpu* cpu, const char* filename) {
    if (!cpu || !filename) return false;
    FILE* f = fopen(filename, "wb");
    if (!f) return false;

    bool ok = true;
    MachineScalars sc;
    state_collect_scalars(cpu, &sc);

    const char* backend_name = cpu->backend ? cpu->backend->name : "";
    uint32_t backend_name_len = (uint32_t)strlen(backend_name);
    uint32_t backend_state_size = cpu->backend ? (uint32_t)cpu->backend->state_size : 0;
    uint32_t ram_size = (uint32_t)cpu->mem_size;
    uint32_t vram_size = (uint32_t)cpu->vram_size;
    uint32_t pit_size = (uint32_t)pit_state_size();
    uint32_t psg_size = (uint32_t)psg_state_size();
    uint32_t fpu_size = (uint32_t)fpu_state_size();
    uint32_t version = STATE_VERSION;

    ok = ok && fwrite(STATE_MAGIC, 1, 8, f) == 8;
    ok = ok && fwrite(&version, sizeof(version), 1, f) == 1;
    ok = ok && fwrite(&backend_name_len, sizeof(backend_name_len), 1, f) == 1;
    ok = ok && fwrite(backend_name, 1, backend_name_len, f) == backend_name_len;
    ok = ok && fwrite(&backend_state_size, sizeof(backend_state_size), 1, f) == 1;
    ok = ok && fwrite(&ram_size, sizeof(ram_size), 1, f) == 1;
    ok = ok && fwrite(&vram_size, sizeof(vram_size), 1, f) == 1;
    ok = ok && fwrite(&pit_size, sizeof(pit_size), 1, f) == 1;
    ok = ok && fwrite(&psg_size, sizeof(psg_size), 1, f) == 1;
    ok = ok && fwrite(&fpu_size, sizeof(fpu_size), 1, f) == 1;

    // CPU common state (one fixed-size block).
    ok = ok && fwrite(&sc, sizeof(sc), 1, f) == 1;

    // Disk controller state, including the image path and sector buffer.
    for (int i = 0; i < DISK_MAX_DRIVES && ok; i++) {
        DiskDriveState ds;
        memset(&ds, 0, sizeof(ds));
        const DiskDrive* src = &cpu->disk_drives[i];
        strncpy(ds.image_path, src->image_path, STATE_DISK_PATH_LEN - 1);
        ds.lba = src->lba;
        ds.buffer = src->buffer;
        ds.count = src->count;
        ds.status = src->status;
        ds.ctrl = src->ctrl;
        ds.buffer_offset = src->buffer_offset;
        ds.din_shadow = src->din_shadow;
        memcpy(ds.sector_buffer, src->sector_buffer, DISK_SECTOR_SIZE);
        ok = ok && fwrite(&ds, sizeof(ds), 1, f) == 1;
    }

    // Payload blocks: zero-fill if a block has no live state so the file
    // layout always matches the size recorded in the header.
    std::vector<uint8_t> buf;
    buf.assign(backend_state_size, 0);
    if (backend_state_size > 0 && cpu->backend_data) {
        memcpy(buf.data(), cpu->backend_data, backend_state_size);
    }
    if (backend_state_size > 0) {
        ok = ok && fwrite(buf.data(), 1, backend_state_size, f) == backend_state_size;
    }
    if (ram_size > 0 && cpu->mem) {
        ok = ok && fwrite(cpu->mem, 1, ram_size, f) == ram_size;
    }
    if (vram_size > 0 && cpu->vram) {
        ok = ok && fwrite(cpu->vram, 1, vram_size, f) == vram_size;
    }

    buf.assign(pit_size, 0);
    if (pit_size > 0 && cpu->pit_data) pit_save_state(cpu, buf.data());
    if (pit_size > 0) {
        ok = ok && fwrite(buf.data(), 1, pit_size, f) == pit_size;
    }

    buf.assign(psg_size, 0);
    if (psg_size > 0 && cpu->psg_data) psg_save_state(cpu, buf.data());
    if (psg_size > 0) {
        ok = ok && fwrite(buf.data(), 1, psg_size, f) == psg_size;
    }

    buf.assign(fpu_size, 0);
    if (fpu_size > 0 && cpu->fpu_data) fpu_save_state(cpu, buf.data());
    if (fpu_size > 0) {
        ok = ok && fwrite(buf.data(), 1, fpu_size, f) == fpu_size;
    }

    fclose(f);
    return ok;
}

bool load_machine_state(Cpu* cpu, const char* filename, std::vector<uint8_t>& memory) {
    (void)memory;
    if (!cpu || !filename) return false;
    FILE* f = fopen(filename, "rb");
    if (!f) return false;

    uint64_t file_size = 0;
    if (!state_file_size(f, &file_size)) {
        fclose(f);
        return false;
    }

    char magic[8] = {0};
    uint32_t version = 0, name_len = 0;
    uint32_t backend_state_size = 0, ram_size = 0, vram_size = 0;
    uint32_t pit_size = 0, psg_size = 0, fpu_size = 0;
    bool ok = true;

    ok = ok && fread(magic, 1, 8, f) == 8 && strncmp(magic, STATE_MAGIC, 7) == 0;
    ok = ok && fread(&version, sizeof(version), 1, f) == 1 && version == STATE_VERSION;
    ok = ok && fread(&name_len, sizeof(name_len), 1, f) == 1 && name_len > 0 && name_len < 256;

    char backend_name[256] = {0};
    if (ok) {
        ok = fread(backend_name, 1, name_len, f) == name_len;
    }
    if (!ok) { fclose(f); return false; }

    if (!cpu->backend || strcmp(cpu->backend->name, backend_name) != 0) {
        fclose(f);
        return false;
    }

    ok = fread(&backend_state_size, sizeof(backend_state_size), 1, f) == 1 &&
         fread(&ram_size, sizeof(ram_size), 1, f) == 1 &&
         fread(&vram_size, sizeof(vram_size), 1, f) == 1 &&
         fread(&pit_size, sizeof(pit_size), 1, f) == 1 &&
         fread(&psg_size, sizeof(psg_size), 1, f) == 1 &&
         fread(&fpu_size, sizeof(fpu_size), 1, f) == 1;
    if (!ok) { fclose(f); return false; }

    // A state file must belong to the same machine: same backend, RAM and VRAM
    // sizes and the same device-state layouts.
    if (!cpu->backend ||
        backend_state_size != cpu->backend->state_size ||
        ram_size != cpu->mem_size ||
        vram_size != cpu->vram_size ||
        pit_size != pit_state_size() ||
        psg_size != psg_state_size() ||
        fpu_size != fpu_state_size() ||
        (backend_state_size > 0 && !cpu->backend_data) ||
        (pit_size > 0 && !cpu->pit_data) ||
        (psg_size > 0 && !cpu->psg_data) ||
        (fpu_size > 0 && !cpu->fpu_data)) {
        fclose(f);
        return false;
    }

    uint64_t expected = 8 + 4 + 4 + (uint64_t)name_len + 6 * 4 +
                        sizeof(MachineScalars) +
                        (uint64_t)DISK_MAX_DRIVES * sizeof(DiskDriveState) +
                        (uint64_t)backend_state_size + ram_size + vram_size +
                        pit_size + psg_size + fpu_size;
    if (file_size != expected) { fclose(f); return false; }

    MachineScalars sc;
    ok = fread(&sc, sizeof(sc), 1, f) == 1;
    if (ok && (sc.kbd_buffer_len < 0 || sc.kbd_buffer_len > (int32_t)sizeof(cpu->kbd_buffer) ||
               sc.kbd_buffer_pos < 0 || sc.kbd_buffer_pos > sc.kbd_buffer_len)) {
        ok = false;
    }

    DiskDriveState ds[DISK_MAX_DRIVES];
    memset(ds, 0, sizeof(ds));
    if (ok) {
        ok = fread(ds, sizeof(DiskDriveState), DISK_MAX_DRIVES, f) == DISK_MAX_DRIVES;
        for (int i = 0; i < DISK_MAX_DRIVES && ok; i++) {
            if (!memchr(ds[i].image_path, '\0', STATE_DISK_PATH_LEN)) ok = false;
        }
    }

    std::vector<uint8_t> backend_buf(backend_state_size);
    std::vector<uint8_t> pit_buf(pit_size);
    std::vector<uint8_t> psg_buf(psg_size);
    std::vector<uint8_t> fpu_buf(fpu_size);

    if (ok && backend_state_size > 0) {
        ok = fread(backend_buf.data(), 1, backend_state_size, f) == backend_state_size;
    }
    if (ok && ram_size > 0) {
        ok = fread(cpu->mem, 1, ram_size, f) == ram_size;
    }
    if (ok && vram_size > 0) {
        ok = fread(cpu->vram, 1, vram_size, f) == vram_size;
    }
    if (ok && pit_size > 0) {
        ok = fread(pit_buf.data(), 1, pit_size, f) == pit_size;
    }
    if (ok && psg_size > 0) {
        ok = fread(psg_buf.data(), 1, psg_size, f) == psg_size;
    }
    if (ok && fpu_size > 0) {
        ok = fread(fpu_buf.data(), 1, fpu_size, f) == fpu_size;
    }

    fclose(f);
    if (!ok) return false;

    // Commit the loaded state only after the whole file has been validated.
    state_apply_scalars(cpu, &sc);

    for (int i = 0; i < DISK_MAX_DRIVES; i++) {
        DiskDrive* dst = &cpu->disk_drives[i];
        disk_drive_free_image(dst);
        memcpy(dst->image_path, ds[i].image_path, STATE_DISK_PATH_LEN);
        dst->image_path[STATE_DISK_PATH_LEN - 1] = '\0';
        dst->lba = ds[i].lba;
        dst->buffer = ds[i].buffer;
        dst->count = ds[i].count;
        dst->status = ds[i].status;
        dst->ctrl = ds[i].ctrl;
        dst->buffer_offset = ds[i].buffer_offset;
        dst->din_shadow = ds[i].din_shadow;
        memcpy(dst->sector_buffer, ds[i].sector_buffer, DISK_SECTOR_SIZE);
    }

    if (backend_state_size > 0) {
        memcpy(cpu->backend_data, backend_buf.data(), backend_state_size);
    }
    if (pit_size > 0) pit_load_state(cpu, pit_buf.data());
    if (psg_size > 0) psg_load_state(cpu, psg_buf.data());
    if (fpu_size > 0) fpu_load_state(cpu, fpu_buf.data());

    cpu->screen_dirty = true;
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
