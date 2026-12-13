// ------------------------------------------------------------------------------
//          charmap.h - Character maps stored in CMOS memory
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------

#ifndef CHARMAP_H
#define CHARMAP_H

#include "cpu_api.h"

#ifdef __cplusplus
extern "C" {
#endif

// Character maps live in CMOS (0x00010000-0x0001FFFF), at the end of the bank.
#define CHARMAP0_ADDR 0x0001E800u   // 256 glyphs 8x8
#define CHARMAP1_ADDR 0x0001F000u   // 256 glyphs 8x16
#define CHARMAP0_SIZE 2048
#define CHARMAP1_SIZE 4096

// Absolute address of a glyph row. glyph_h is 8 or 16, row is 0..glyph_h-1.
// Returns 0xFFFFFFFF when the map is outside memory.
uint32_t charmap_row_addr(Cpu* cpu, uint32_t base, int glyph_h, uint8_t ch, int row);

// One glyph row of a character map. Falls back to the built-in font when the
// map is outside memory, so a broken CHARMAP_BASE never hides the text.
uint8_t charmap_row(Cpu* cpu, uint32_t base, int glyph_h, uint8_t ch, int row);

// Copy the built-in fonts into CMOS (charmap0 = 8x8, charmap1 = 8x16).
// The BIOS default character maps are always available after this call.
void charmap_preload(Cpu* cpu);

// Restore CHARMAP_BASE88 / CHARMAP_BASE816 to the built-in font addresses.
void charmap_reset_regs(Cpu* cpu);

// Character-map base for a glyph height (8 or 16), from CHARMAP_BASE88/816.
// Falls back to the built-in map address when the register is zero.
uint32_t charmap_base_for_height(Cpu* cpu, int glyph_h);

// Write CHAR_RES / CHARMAP_BASE for a glyph size (8x8 or 8x16). The active
// CHARMAP_BASE follows CHARMAP_BASE88 or CHARMAP_BASE816 for that height.
void charmap_set_regs(Cpu* cpu, int glyph_h);

#ifdef __cplusplus
}
#endif

#endif // CHARMAP_H
