// ------------------------------------------------------------------------------
//          term_res.h - Synchronous terminal resolution helper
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

#ifndef TERM_RES_H
#define TERM_RES_H

#include "cpu_api.h"

#ifdef __cplusplus
extern "C" {
#endif

// Update cpu->term_res_x/y from the current VC_MODE byte in CPU memory.
// This mirrors the resolution table used by the default video card so that
// the CPU backend can report the correct resolution before the first render.
void term_res_update(Cpu* cpu);

// Clamp TERM_POS_X/Y and the internal text cursor to the current grid.
// Must be called whenever term_res_x/y changes: after switching from a wider
// or taller mode (e.g. 80x25 -> 40x30 -> 80x25) a stale cursor would otherwise
// point outside the visible cells and text would be placed in the wrong cell
// or dropped entirely.
void term_res_clamp_cursor(Cpu* cpu);

#ifdef __cplusplus
}
#endif

#endif // TERM_RES_H
