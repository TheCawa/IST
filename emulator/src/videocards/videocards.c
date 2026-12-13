// ------------------------------------------------------------------------------
//          videocards.c - Video card registry
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------

#include "videocards.h"
#include "charmap.h"
#include <stdio.h>
#include <string.h>

const VideoCard* const g_video_cards[] = {
    &g_videocard_cva,
    &g_videocard_scva,
    &g_videocard_tva,
    &g_videocard_mva,
    NULL
};

// Old names stay valid so existing scripts and configs keep working.
static const char* const g_video_card_aliases[][2] = {
    { "default",      "CVA" },
    { "default-text", "TVA" },
    { "default-mono", "MVA" },
};

const VideoCard* videocard_find_by_name(const char* name) {
    if (!name) return NULL;
    for (int i = 0; g_video_cards[i]; i++) {
        if (strcmp(g_video_cards[i]->name, name) == 0) {
            return g_video_cards[i];
        }
    }
    for (size_t i = 0; i < sizeof(g_video_card_aliases) / sizeof(g_video_card_aliases[0]); i++) {
        if (strcmp(g_video_card_aliases[i][0], name) == 0) {
            return videocard_find_by_name(g_video_card_aliases[i][1]);
        }
    }
    return NULL;
}

const VideoCard* videocard_get_default(void) {
    return g_video_cards[0];
}

void videocard_print_list(void) {
    printf("Available video cards:\n");
    for (int i = 0; g_video_cards[i]; i++) {
        printf("  %-6s - %s\n", g_video_cards[i]->name, g_video_cards[i]->description);
    }
}

bool videocard_is_mmio(uint32_t addr) {
    return addr == VC_CHARMAP_BASE_ADDR ||
           addr == VC_CHARMAP_BASE88_ADDR ||
           addr == VC_CHARMAP_BASE816_ADDR ||
           addr == VC_STATUS_ADDR ||
           addr == VC_CHAR_RES_ADDR;
}

// Mask for the access width. The radio enum is shared by every backend:
// 0 = byte, 1 = word, 2 = dword, larger = full register.
static uint64_t vc_mode_mask(int mode) {
    if (mode == 0) return 0xFF;
    if (mode == 1) return 0xFFFF;
    if (mode == 2) return 0xFFFFFFFFu;
    return 0xFFFFFFFFFFFFFFFFULL;
}

uint64_t videocard_read_mmio(Cpu* cpu, uint32_t addr, int mode) {
    uint32_t val = 0;
    switch (addr) {
        case VC_CHARMAP_BASE_ADDR:   val = cpu ? cpu->vc_charmap_base : 0;    break;
        case VC_CHARMAP_BASE88_ADDR: val = cpu ? cpu->vc_charmap_base88 : 0;  break;
        case VC_CHARMAP_BASE816_ADDR: val = cpu ? cpu->vc_charmap_base816 : 0; break;
        case VC_STATUS_ADDR:         val = cpu ? cpu->vc_status : 0;          break;
        case VC_CHAR_RES_ADDR:       val = cpu ? cpu->vc_char_res : 0;        break;
        default: return 0;
    }
    return (uint64_t)val & vc_mode_mask(mode);
}

void videocard_write_mmio(Cpu* cpu, uint32_t addr, uint64_t val, int mode) {
    (void)mode;
    if (!cpu) return;

    // Current glyph height selects which map register is active. A mode change
    // goes through charmap_set_regs(), which copies the matching register into
    // CHARMAP_BASE, so the two maps follow the video mode automatically.
    uint32_t glyph_h = cpu->vc_char_res & 0xFFFFu;

    if (addr == VC_CHARMAP_BASE_ADDR) {
        // Program may point the text renderer to its own character map.
        cpu->vc_charmap_base = (uint32_t)(val & 0xFFFFFFFFu);
        cpu->screen_dirty = true;
    } else if (addr == VC_CHARMAP_BASE88_ADDR) {
        cpu->vc_charmap_base88 = (uint32_t)(val & 0xFFFFFFFFu);
        if (glyph_h == 8) {
            cpu->vc_charmap_base = charmap_base_for_height(cpu, 8);
            cpu->screen_dirty = true;
        }
    } else if (addr == VC_CHARMAP_BASE816_ADDR) {
        cpu->vc_charmap_base816 = (uint32_t)(val & 0xFFFFFFFFu);
        if (glyph_h == 16) {
            cpu->vc_charmap_base = charmap_base_for_height(cpu, 16);
            cpu->screen_dirty = true;
        }
    }
    // VIDEO_STATUS and CHAR_RES are read-only.
}
