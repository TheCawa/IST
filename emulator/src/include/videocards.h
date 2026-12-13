// ------------------------------------------------------------------------------
//          videocards.h - Video card registry header
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------

#ifndef VIDEOCARDS_H
#define VIDEOCARDS_H

#include "videocard.h"

#ifdef __cplusplus
extern "C" {
#endif

// Built-in video cards.
extern const VideoCard g_videocard_cva;    // Color Video Array
extern const VideoCard g_videocard_scva;   // Super Color Video Array
extern const VideoCard g_videocard_tva;    // Text Video Array
extern const VideoCard g_videocard_mva;    // Mono Video Array

// Null-terminated array of all registered video cards.
extern const VideoCard* const g_video_cards[];

// Find a video card by name. Returns NULL if not found.
const VideoCard* videocard_find_by_name(const char* name);

// Return the default video card (first in the registry).
const VideoCard* videocard_get_default(void);

// Print a list of available video cards to stdout.
void videocard_print_list(void);

// True when the address belongs to a video card register.
bool videocard_is_mmio(uint32_t addr);

// Read a video card register. Returns the value masked to the access width.
uint64_t videocard_read_mmio(Cpu* cpu, uint32_t addr, int mode);

// Write a video card register. Read-only registers ignore the write.
void videocard_write_mmio(Cpu* cpu, uint32_t addr, uint64_t val, int mode);

extern uint32_t emu_video_ticks(void);

#ifdef __cplusplus
}
#endif

#endif // VIDEOCARDS_H
