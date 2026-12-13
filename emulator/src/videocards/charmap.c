// ------------------------------------------------------------------------------
//          charmap.c - Character maps stored in CMOS memory
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------

// The text modes take their glyphs from memory, not from the compiled-in font:
//   0x0001E800 - Charmap0: 256 glyphs 8x8  (2048 bytes)
//   0x0001F000 - Charmap1: 256 glyphs 8x16 (4096 bytes)
// The emulator loads the built-in CP437 font into both maps at reset, so the
// default text looks the same as before. Software may edit the maps and point
// CHARMAP_BASE to its own copy.

#include "charmap.h"
#include "font8x8.h"
#include "font8x16.h"
#include <string.h>

#define CHARMAP_GLYPH_W 8

uint32_t charmap_row_addr(Cpu* cpu, uint32_t base, int glyph_h, uint8_t ch, int row) {
    if (!cpu || !cpu->mem || glyph_h <= 0) return 0xFFFFFFFFu;
    uint32_t addr = base + (uint32_t)ch * (uint32_t)glyph_h + (uint32_t)row;
    if (addr >= cpu->mem_size) return 0xFFFFFFFFu;
    return addr;
}

uint8_t charmap_row(Cpu* cpu, uint32_t base, int glyph_h, uint8_t ch, int row) {
    uint32_t addr = charmap_row_addr(cpu, base, glyph_h, ch, row);
    if (addr != 0xFFFFFFFFu) return cpu->mem[addr];

    // Out-of-range map: show the built-in font instead.
    if (glyph_h == 8) {
        return (uint8_t)((font8x8[ch] >> ((row & 7) * 8)) & 0xFF);
    }
    return font8x16[ch][row & 15];
}

void charmap_preload(Cpu* cpu) {
    if (!cpu || !cpu->mem) return;

    if ((size_t)CHARMAP0_ADDR + CHARMAP0_SIZE <= cpu->mem_size) {
        for (int ch = 0; ch < 256; ch++) {
            for (int row = 0; row < 8; row++) {
                cpu->mem[CHARMAP0_ADDR + (uint32_t)ch * 8 + (uint32_t)row] =
                    (uint8_t)((font8x8[ch] >> (row * 8)) & 0xFF);
            }
        }
    }
    if ((size_t)CHARMAP1_ADDR + CHARMAP1_SIZE <= cpu->mem_size) {
        memcpy(cpu->mem + CHARMAP1_ADDR, font8x16, CHARMAP1_SIZE);
    }
}

void charmap_reset_regs(Cpu* cpu) {
    if (!cpu) return;
    cpu->vc_charmap_base88 = CHARMAP0_ADDR;
    cpu->vc_charmap_base816 = CHARMAP1_ADDR;
}

uint32_t charmap_base_for_height(Cpu* cpu, int glyph_h) {
    uint32_t base;
    if (glyph_h == 8) {
        base = cpu ? cpu->vc_charmap_base88 : 0;
        if (base == 0) base = CHARMAP0_ADDR;
    } else {
        base = cpu ? cpu->vc_charmap_base816 : 0;
        if (base == 0) base = CHARMAP1_ADDR;
    }
    return base;
}

void charmap_set_regs(Cpu* cpu, int glyph_h) {
    if (!cpu) return;
    cpu->vc_char_res = ((uint32_t)CHARMAP_GLYPH_W << 16) | (uint32_t)(glyph_h & 0xFFFF);
    cpu->vc_charmap_base = charmap_base_for_height(cpu, glyph_h);
}
