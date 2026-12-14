// ------------------------------------------------------------------------------
//          cva.c - Color Video Array (CVA) and Super Color Video Array (SCVA)
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------

// -----------------------------------------------------------------------------
// CVA  - Color Video Array: combined text and graphics card.
// SCVA - Super Color Video Array: same registers, more modes.
//
// Mode is selected by writing to VC_MODE (0x0002001A).
// Text glyphs come from CHARMAP_BASE (0x00020014). CHAR_RES (0x0002001E)
// reports the glyph size of the current mode. VIDEO_STATUS (0x0002001D) bit 0
// is set when VC_MODE holds a mode that this card does not have.
//
// CVA modes:
//   0x00 - 80x25, 8x16 glyphs, 16 colors (640x400)
//   0x01 - graphics 320x200, 256 colors
//   0x10 - 40x30, 8x8 glyphs, 16 colors (320x240)
//   0x11 - 80x60, 8x8 glyphs, 16 colors (640x480)
//   0x12 - 80x30, 8x16 glyphs, 16 colors (640x480)
//   0x20 - graphics 320x240, 256 colors
//   0x21 - graphics 640x480, 256 colors
//   0x22 - graphics 800x600, 256 colors
//
// SCVA adds the CVA modes plus:
//   0x02 - 80x25, 8x16 glyphs, 256 colors (640x400)
//   0x13 - 100x40, 8x16 glyphs, 16 colors (800x640)
//   0x14 - 100x40, 8x16 glyphs, 256 colors (800x640)
//   0x15 - 80x60, 8x8 glyphs, 256 colors (640x480)
//   0x16 - 80x30, 8x16 glyphs, 256 colors (640x480)
//   0x23 - graphics 800x600, 65536 colors (RGB565)
//   0x24 - graphics 1024x768, 65536 colors (RGB565)
//
// In a 256-color text mode the attribute byte selects the palette entry of the
// glyph and the background is black. In a 16-color mode the attribute holds
// fg in the low nibble and bg in the high nibble.
// -----------------------------------------------------------------------------

#include "videocard.h"
#include "videocards.h"
#include "charmap.h"
#include "font8x8.h"
#include "font8x16.h"
#include "term_res.h"
#include <string.h>

#define DEFAULT_MODE_ADDR   0x0002001A
#define DEFAULT_CURSOR_STYLE_ADDR 0x0002001C

#define MAX_TEXT_COLS 100
#define MAX_TEXT_ROWS 60
#define MAX_GFX_WIDTH  1024
#define MAX_GFX_HEIGHT 768

// 16-color VGA palette (ARGB)
static const uint32_t default_palette[16] = {
    0xFF000000, 0xFF0000AA, 0xFF00AA00, 0xFF00AAAA,
    0xFFAA0000, 0xFFAA00AA, 0xFFAA5500, 0xFFAAAAAA,
    0xFF555555, 0xFF5555FF, 0xFF55FF55, 0xFF55FFFF,
    0xFFFF5555, 0xFFFF55FF, 0xFFFFFF55, 0xFFFFFFFF
};

// Standard VGA 256-color palette (6x6x6 color cube + 40 grayscale entries).
static uint32_t vga_palette[256];

static void default_build_vga_palette(void) {
    int idx = 0;
    for (int r = 0; r < 6; r++) {
        for (int g = 0; g < 6; g++) {
            for (int b = 0; b < 6; b++) {
                uint8_t rv = (uint8_t)(r * 51);
                uint8_t gv = (uint8_t)(g * 51);
                uint8_t bv = (uint8_t)(b * 51);
                vga_palette[idx++] = 0xFF000000 | ((uint32_t)rv << 16) | ((uint32_t)gv << 8) | bv;
            }
        }
    }
    // Remaining 40 entries: grayscale ramp.
    for (int i = 0; i < 40; i++) {
        uint8_t v = (uint8_t)(i * 255 / 39);
        vga_palette[idx++] = 0xFF000000 | ((uint32_t)v << 16) | ((uint32_t)v << 8) | v;
    }
}

typedef enum {
    MODE_TYPE_TEXT,
    MODE_TYPE_GFX
} ModeType;

typedef struct {
    uint8_t   id;
    ModeType  type;
    int       width;
    int       height;
    // text-only
    int       cols;
    int       rows;
    int       font_w;
    int       font_h;      // glyph height: 8 or 16, also the on-screen height
    int       text_colors; // 16 or 256
    // graphics-only
    int       gfx_bpp;     // bytes per pixel: 1 (256 colors) or 2 (65536 colors)
} VideoMode;

#define VM_TEXT(id, w, h, c, r, fw, fh, colors) \
    { (id), MODE_TYPE_TEXT, (w), (h), (c), (r), (fw), (fh), (colors), 0 }
#define VM_GFX(id, w, h, bpp) \
    { (id), MODE_TYPE_GFX, (w), (h), 0, 0, 0, 0, 0, (bpp) }

static const VideoMode cva_modes[] = {
    VM_TEXT(0x00, 640, 400, 80, 25, 8, 16, 16),
    VM_GFX (0x01, 320, 200, 1),
    VM_TEXT(0x10, 320, 240, 40, 30, 8, 8, 16),
    VM_TEXT(0x11, 640, 480, 80, 60, 8, 8, 16),
    VM_TEXT(0x12, 640, 480, 80, 30, 8, 16, 16),
    VM_GFX (0x20, 320, 240, 1),
    VM_GFX (0x21, 640, 480, 1),
    VM_GFX (0x22, 800, 600, 1),
};
#define CVA_MODE_COUNT ((int)(sizeof(cva_modes) / sizeof(cva_modes[0])))

static const VideoMode scva_modes[] = {
    VM_TEXT(0x00, 640, 400, 80, 25, 8, 16, 16),
    VM_GFX (0x01, 320, 200, 1),
    VM_TEXT(0x10, 320, 240, 40, 30, 8, 8, 16),
    VM_TEXT(0x11, 640, 480, 80, 60, 8, 8, 16),
    VM_TEXT(0x12, 640, 480, 80, 30, 8, 16, 16),
    VM_GFX (0x20, 320, 240, 1),
    VM_GFX (0x21, 640, 480, 1),
    VM_GFX (0x22, 800, 600, 1),
    VM_TEXT(0x02, 640, 400, 80, 25, 8, 16, 256),
    VM_TEXT(0x13, 800, 640, 100, 40, 8, 16, 16),
    VM_TEXT(0x14, 800, 640, 100, 40, 8, 16, 256),
    VM_TEXT(0x15, 640, 480, 80, 60, 8, 8, 256),
    VM_TEXT(0x16, 640, 480, 80, 30, 8, 16, 256),
    VM_GFX (0x23, 800, 600, 2),
    VM_GFX (0x24, 1024, 768, 2),
};
#define SCVA_MODE_COUNT ((int)(sizeof(scva_modes) / sizeof(scva_modes[0])))

static const VideoMode* g_modes = cva_modes;
static int g_mode_count = CVA_MODE_COUNT;

static SDL_Texture* default_texture = NULL;
static SDL_Renderer* default_renderer = NULL;
static uint32_t default_prev_text[MAX_TEXT_COLS * MAX_TEXT_ROWS];
static uint16_t default_prev_gfx[MAX_GFX_WIDTH * MAX_GFX_HEIGHT];
static int default_initialized = 0;
static const VideoMode* default_current_mode = NULL;
static int default_force_redraw = 1;
static uint32_t default_prev_base = 0xFFFFFFFFu;
static uint32_t default_prev_cursor_x = 0xFFFFFFFFu;
static uint32_t default_prev_cursor_y = 0xFFFFFFFFu;
static bool default_prev_cursor_visible = false;
static bool default_prev_text_blink = false;
static uint8_t default_prev_cursor_style = 0xFF;
static bool default_text_blink_state = false;
static int g_charmap_loaded = 0;
static int g_reg_glyph_h = -1;

// Host color-depth request: 0 = use the mode default, 16 = limit to 16 colors.
// 256 and 65536 keep the mode depth; 16bpp modes always use RGB565.
static int g_force_colors = 0;

static void default_set_color_depth(int colors) {
    if (colors != 16 && colors != 256 && colors != 65536) colors = 0;
    if (g_force_colors == colors) return;
    g_force_colors = colors;
    default_force_redraw = 1;
}

static const VideoMode* default_find_mode(uint8_t id) {
    for (int i = 0; i < g_mode_count; i++) {
        if (g_modes[i].id == id) return &g_modes[i];
    }
    return NULL;
}

static inline uint32_t default_get_color(uint8_t attr, int is_fg) {
    uint8_t idx = is_fg ? (attr & 0x0F) : ((attr >> 4) & 0x0F);
    return default_palette[idx];
}

static int default_recreate_texture(const VideoMode* mode, SDL_Renderer* renderer) {
    if (default_texture) {
        SDL_DestroyTexture(default_texture);
        default_texture = NULL;
    }

    default_texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_ARGB8888,
                                        SDL_TEXTUREACCESS_STREAMING, mode->width, mode->height);
    if (!default_texture) return -1;

    SDL_SetTextureBlendMode(default_texture, SDL_BLENDMODE_NONE);
#if SDL_VERSION_ATLEAST(2, 0, 12)
    SDL_SetTextureScaleMode(default_texture, SDL_ScaleModeNearest);
#endif

    memset(default_prev_text, 0xFF, sizeof(default_prev_text));
    memset(default_prev_gfx,  0xFF, sizeof(default_prev_gfx));
    default_prev_base = 0xFFFFFFFFu;
    default_prev_cursor_x = 0xFFFFFFFFu;
    default_prev_cursor_y = 0xFFFFFFFFu;
    default_prev_cursor_visible = false;
    default_prev_text_blink = false;
    default_prev_cursor_style = 0xFF;
    default_text_blink_state = false;

    default_current_mode = mode;
    default_force_redraw = 1;
    return 0;
}

static int cva_init_common(SDL_Renderer* renderer, const VideoMode* modes, int count) {
    if (default_initialized) return 0;
    g_modes = modes;
    g_mode_count = count;
    g_charmap_loaded = 0;
    g_reg_glyph_h = -1;
    default_renderer = renderer;
    default_current_mode = NULL;
    default_force_redraw = 1;
    default_build_vga_palette();
    default_initialized = 1;
    return 0;
}

static int cva_init(SDL_Renderer* renderer) {
    return cva_init_common(renderer, cva_modes, CVA_MODE_COUNT);
}

static int scva_init(SDL_Renderer* renderer) {
    return cva_init_common(renderer, scva_modes, SCVA_MODE_COUNT);
}

static void default_shutdown(void) {
    if (default_texture) {
        SDL_DestroyTexture(default_texture);
        default_texture = NULL;
    }
    default_renderer = NULL;
    default_initialized = 0;
    default_current_mode = NULL;
    g_charmap_loaded = 0;
    g_reg_glyph_h = -1;
}

static uint8_t default_get_mode_id(Cpu* cpu) {
    if (!cpu || !cpu->mem) return 0x00;
    if (DEFAULT_MODE_ADDR < cpu->mem_size) {
        return cpu->mem[DEFAULT_MODE_ADDR];
    }
    return 0x00;
}

static inline uint32_t default_norm_base(Cpu* cpu) {
    if (!cpu || !cpu->vram || cpu->vram_size == 0) return 0;
    return (uint32_t)((uint64_t)cpu->term_buffer % cpu->vram_size);
}

static inline uint8_t default_cursor_style(Cpu* cpu) {
    if (!cpu || !cpu->mem || DEFAULT_CURSOR_STYLE_ADDR >= cpu->mem_size) return 0;
    return cpu->mem[DEFAULT_CURSOR_STYLE_ADDR];
}

static inline void default_draw_cursor_px(uint32_t* pixels, int stride, int w, int h, int x, int y) {
    if (x >= 0 && x < w && y >= 0 && y < h) {
        pixels[y * stride + x] = 0xFFFFFFFF;
    }
}

static void default_update_term_res(Cpu* cpu) {
    term_res_update(cpu);
    uint8_t id = default_get_mode_id(cpu);
    cpu->vc_status = default_find_mode(id) ? 0 : VIDEO_STATUS_MODE_INVALID;
}

static void default_reset(Cpu* cpu) {
    if (!cpu || !cpu->mem) return;

    // Reset to 80x25 text mode on CPU reset.
    if (DEFAULT_MODE_ADDR < cpu->mem_size) {
        cpu->mem[DEFAULT_MODE_ADDR] = 0x00;
    }

    // Clear the largest possible VRAM area.
    uint32_t size = MAX_GFX_WIDTH * MAX_GFX_HEIGHT * 2;
    if (size > cpu->vram_size) size = (uint32_t)cpu->vram_size;
    if (cpu->vram && size > 0) {
        memset(cpu->vram, 0, size);
    }

    // The BIOS default character maps are always present after a reset.
    charmap_preload(cpu);
    charmap_reset_regs(cpu);
    g_charmap_loaded = 1;
    charmap_set_regs(cpu, 16);
    g_reg_glyph_h = 16;

    cpu->screen_dirty = 1;
    default_current_mode = NULL; // force texture recreation
    default_force_redraw = 1;
}

static void default_update_text(Cpu* cpu, const VideoMode* mode) {
    uint32_t* pixels = NULL;
    int pitch = 0;
    if (SDL_LockTexture(default_texture, NULL, (void**)&pixels, &pitch) != 0) return;

    int stride = pitch / sizeof(uint32_t);
    uint32_t base = default_norm_base(cpu);
    uint32_t charmap = cpu->vc_charmap_base;
    int dirty = cpu->screen_dirty;
    bool cursor_visible = cpu->term_cursor_visible;
    uint32_t cx = cpu->term_pos_x;
    uint32_t cy = cpu->term_pos_y;
    bool cursor_blink = default_text_blink_state;

    for (int row = 0; row < mode->rows; row++) {
        for (int col = 0; col < mode->cols; col++) {
            int cell_idx = row * mode->cols + col;
            uint8_t ch = ' ';
            uint8_t attr = 0x07;

            if (cpu->vram && cpu->vram_size > 0) {
                uint32_t a0 = (base + (uint32_t)cell_idx * 2) % cpu->vram_size;
                uint32_t a1 = (a0 + 1) % cpu->vram_size;

                ch = cpu->vram[a0];
                attr = cpu->vram[a1];
            }

            uint32_t cell_hash = ((uint32_t)ch << 8) | attr;
            bool is_cursor = cursor_visible && cursor_blink && (uint32_t)col == cx && (uint32_t)row == cy;
            if (!dirty && !default_force_redraw && !is_cursor && default_prev_text[cell_idx] == cell_hash) continue;
            default_prev_text[cell_idx] = cell_hash;

            uint32_t fg, bg;
            int text_colors = (g_force_colors == 16) ? 16 : mode->text_colors;
            if (text_colors == 256) {
                fg = vga_palette[attr];
                bg = vga_palette[0];
            } else {
                fg = default_get_color(attr, 1);
                bg = default_get_color(attr, 0);
            }
            if (is_cursor) {
                uint32_t tmp = fg; fg = bg; bg = tmp;
            }

            int px0 = col * mode->font_w;
            int py0 = row * mode->font_h;

            for (int bit_y = 0; bit_y < mode->font_h; bit_y++) {
                uint8_t row_bits = charmap_row(cpu, charmap, mode->font_h, ch, bit_y);
                int py = py0 + bit_y;

                for (int bit_x = 0; bit_x < mode->font_w; bit_x++) {
                    int px = px0 + bit_x;
                    int active = (row_bits >> (7 - bit_x)) & 1;

                    if (py < mode->height && px < mode->width) {
                        pixels[py * stride + px] = active ? fg : bg;
                    }
                }
            }
        }
    }

    SDL_UnlockTexture(default_texture);
}

static void default_update_gfx(Cpu* cpu, const VideoMode* mode) {
    uint32_t* pixels = NULL;
    int pitch = 0;
    if (SDL_LockTexture(default_texture, NULL, (void**)&pixels, &pitch) != 0) return;

    int stride = pitch / sizeof(uint32_t);
    uint32_t base = default_norm_base(cpu);
    int dirty = cpu->screen_dirty;
    int bpp = (mode->gfx_bpp == 2) ? 2 : 1;

    for (int y = 0; y < mode->height; y++) {
        for (int x = 0; x < mode->width; x++) {
            int idx = y * mode->width + x;
            uint16_t value = 0;

            if (cpu->vram && cpu->vram_size > 0) {
                uint32_t off = (base + (uint32_t)idx * (uint32_t)bpp) % cpu->vram_size;
                if (bpp == 2) {
                    uint32_t off1 = (off + 1) % cpu->vram_size;
                    value = (uint16_t)(((uint16_t)cpu->vram[off] << 8) | cpu->vram[off1]);
                } else {
                    value = cpu->vram[off];
                }
            }
            if (!dirty && !default_force_redraw && default_prev_gfx[idx] == value) continue;
            default_prev_gfx[idx] = value;

            if (bpp == 2) {
                // RGB565: two bytes per pixel, big-endian.
                uint32_t r5 = (value >> 11) & 0x1F;
                uint32_t g6 = (value >> 5)  & 0x3F;
                uint32_t b5 =  value        & 0x1F;
                uint32_t r8 = (r5 << 3) | (r5 >> 2);
                uint32_t g8 = (g6 << 2) | (g6 >> 4);
                uint32_t b8 = (b5 << 3) | (b5 >> 2);
                pixels[y * stride + x] = 0xFF000000 | (r8 << 16) | (g8 << 8) | b8;
            } else if (g_force_colors == 16) {
                pixels[y * stride + x] = default_palette[value & 0x0F];
            } else {
                pixels[y * stride + x] = vga_palette[value & 0xFF];
            }
        }
    }

    // Draw crosshair cursor if visible.
    if (cpu->term_cursor_visible) {
        uint32_t cx = cpu->term_pos_x;
        uint32_t cy = cpu->term_pos_y;

        if (cx < (uint32_t)mode->width && cy < (uint32_t)mode->height) {
            uint8_t style = default_cursor_style(cpu);
            int x = (int)cx;
            int y = (int)cy;

            if (style == 1) {
                // Dot
                default_draw_cursor_px(pixels, stride, mode->width, mode->height, x, y);
            } else if (style == 2) {
                // Small cross 5x5
                for (int d = -2; d <= 2; d++) {
                    default_draw_cursor_px(pixels, stride, mode->width, mode->height, x + d, y);
                    default_draw_cursor_px(pixels, stride, mode->width, mode->height, x, y + d);
                }
            } else if (style == 3) {
                // Box 5x5 outline
                for (int dy = -2; dy <= 2; dy++) {
                    for (int dx = -2; dx <= 2; dx++) {
                        if (dx == -2 || dx == 2 || dy == -2 || dy == 2) {
                            default_draw_cursor_px(pixels, stride, mode->width, mode->height, x + dx, y + dy);
                        }
                    }
                }
            } else {
                // Default crosshair 9x9
                for (int dx = -4; dx <= 4; dx++) {
                    default_draw_cursor_px(pixels, stride, mode->width, mode->height, x + dx, y);
                }

                for (int dy = -4; dy <= 4; dy++) {
                    default_draw_cursor_px(pixels, stride, mode->width, mode->height, x, y + dy);
                }
            }
        }
    }

    SDL_UnlockTexture(default_texture);
}

static void default_update(Cpu* cpu) {
    if (!cpu || !cpu->backend || !default_renderer) return;

    if (!g_charmap_loaded) {
        charmap_preload(cpu);
        g_charmap_loaded = 1;
    }

    uint8_t mode_id = default_get_mode_id(cpu);
    const VideoMode* mode = default_find_mode(mode_id);
    uint8_t status = 0;
    if (!mode) {
        // Mode does not exist on this card: keep 80x25 and report it.
        mode = &g_modes[0];
        status = VIDEO_STATUS_MODE_INVALID;
    }
    if (cpu->vc_status != status) cpu->vc_status = status;

    if (mode->type == MODE_TYPE_TEXT && g_reg_glyph_h != mode->font_h) {
        charmap_set_regs(cpu, mode->font_h);
        g_reg_glyph_h = mode->font_h;
    }

    if (mode != default_current_mode) {
        if (default_recreate_texture(mode, default_renderer) != 0) return;
        cpu->screen_dirty = 1;
    }

    if (!default_texture) return;

    // Publish current resolution so software can read it from TERM_RES_X/Y.
    if (mode->type == MODE_TYPE_GFX) {
        cpu->term_res_x = (uint32_t)mode->width;
        cpu->term_res_y = (uint32_t)mode->height;
    } else {
        cpu->term_res_x = (uint32_t)mode->cols;
        cpu->term_res_y = (uint32_t)mode->rows;
    }
    // Keep the cursor inside the new grid after a mode switch (e.g. 0x10).
    term_res_clamp_cursor(cpu);
    uint32_t base = default_norm_base(cpu);
    bool blink = (mode->type == MODE_TYPE_TEXT) && (((emu_video_ticks() / 500) & 1) == 0);
    uint8_t cursor_style = default_cursor_style(cpu);

    if (base != default_prev_base ||
        cpu->term_pos_x != default_prev_cursor_x ||
        cpu->term_pos_y != default_prev_cursor_y ||
        cpu->term_cursor_visible != default_prev_cursor_visible ||
        blink != default_prev_text_blink ||
        cursor_style != default_prev_cursor_style) {
        default_force_redraw = 1;

        default_prev_base = base;
        default_prev_cursor_x = cpu->term_pos_x;
        default_prev_cursor_y = cpu->term_pos_y;
        default_prev_cursor_visible = cpu->term_cursor_visible;
        default_prev_text_blink = blink;
        default_prev_cursor_style = cursor_style;
    }

    default_text_blink_state = blink;
    if (mode->type == MODE_TYPE_GFX) {
        default_update_gfx(cpu, mode);
    } else {
        default_update_text(cpu, mode);
    }

    cpu->screen_dirty = 0;
    default_force_redraw = 0;
}

static SDL_Texture* default_get_texture(void) {
    return default_texture;
}

static int default_get_display_width(void) {
    return default_current_mode ? default_current_mode->width : 640;
}

static int default_get_display_height(void) {
    return default_current_mode ? default_current_mode->height : 400;
}

const VideoCard g_videocard_cva = {
    .name        = "CVA",
    .description = "Color Video Array: text 80x25,40x30,80x60,80x30 + graphics 320x200..800x600",
    .init        = cva_init,
    .shutdown    = default_shutdown,
    .reset       = default_reset,
    .update_term_res = default_update_term_res,
    .set_color_depth = default_set_color_depth,
    .update      = default_update,
    .get_texture = default_get_texture,
    .get_display_width  = default_get_display_width,
    .get_display_height = default_get_display_height,
};

const VideoCard g_videocard_scva = {
    .name        = "SCVA",
    .description = "Super Color Video Array: CVA modes + 640x400/800x640/1024x768, 256 and 65536 colors",
    .init        = scva_init,
    .shutdown    = default_shutdown,
    .reset       = default_reset,
    .update_term_res = default_update_term_res,
    .set_color_depth = default_set_color_depth,
    .update      = default_update,
    .get_texture = default_get_texture,
    .get_display_width  = default_get_display_width,
    .get_display_height = default_get_display_height,
};
