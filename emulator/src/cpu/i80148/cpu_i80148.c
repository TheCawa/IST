// ------------------------------------------------------------------------------
//          cpu_i80148.c - i80148 CPU backend implementation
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

#include "cpu_i80148.h"
#include "cpu_api.h"
#include "system.h"
#include "rtc.h"
#include "pit.h"
#include "rng.h"
#include "psg.h"
#include "fpu.h"
#include "input.h"
#include <stdio.h>
#include "devclass.h"
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

// Access i80148-specific state stored in cpu->backend_data
static inline i80148_State* state(Cpu* cpu) {
    return (i80148_State*)cpu->backend_data;
}

static void term_clear(Cpu* cpu);

void cpu_init_i80148(Cpu* cpu) {
    if (cpu->backend_data) {
        memset(cpu->backend_data, 0, sizeof(i80148_State));
    }
    cpu->term_buffer = 0;
    if (cpu->mem && VRAM_BANK_REG_I80148 < cpu->mem_size) {
        cpu->mem[VRAM_BANK_REG_I80148] = 0; // BANK: window follows TERM_BUFFER
    }
    cpu->term_attr = 0x00000007;  // fg=7 (white), bg=0 (black)
    cpu->term_res_x = TERM_COLS_I80148;
    cpu->term_res_y = TERM_ROWS_I80148;
    cpu->term_pos_x = 0;
    cpu->term_pos_y = 0;
    cpu->term_cursor_x = 0;
    cpu->term_cursor_y = 0;
    cpu->term_cursor_visible = true;
    cpu->term_scroll_enabled = true;
    cpu->irq_enabled = false;
    cpu->halted = false;
    cpu->screen_dirty = true;
    cpu->bios_error_code = 0;
    input_init(cpu);
    pit_reset_pending(cpu);
    rng_init(cpu);
    psg_bind_cpu(cpu);
    fpu_bind_cpu(cpu);
    term_clear(cpu);
}

void cpu_reset_i80148(Cpu* cpu) {
    if (cpu->backend_data) {
        memset(cpu->backend_data, 0, sizeof(i80148_State));
    }
    cpu->halted = false;
    cpu->irq_enabled = false;
    cpu->screen_dirty = true;
    cpu->term_buffer = 0;
    if (cpu->mem && VRAM_BANK_REG_I80148 < cpu->mem_size) {
        cpu->mem[VRAM_BANK_REG_I80148] = 0; // BANK: window follows TERM_BUFFER
    }
    cpu->term_attr = 0x00000007;
    cpu->term_res_x = TERM_COLS_I80148;
    cpu->term_res_y = TERM_ROWS_I80148;
    cpu->term_pos_x = 0;
    cpu->term_pos_y = 0;
    cpu->term_cursor_x = 0;
    cpu->term_cursor_y = 0;
    cpu->term_cursor_visible = true;
    cpu->term_scroll_enabled = true;
    cpu->bios_error_code = 0;
    input_reset(cpu);
    pit_reset_pending(cpu);
    rng_reset(cpu);
    psg_reset(cpu);
    fpu_reset(cpu);
    term_clear(cpu);
}

static const uint64_t MODE_MASKS[] = {
    0xFF,           // BYTE
    0xFFFF,         // WORD
    0xFFFFFFFF,     // DWORD
    0xFFFFFFFFFFFFFFFF,
    0xFFFFFFFFFFFFFFFF
};

static int mode_size(CpuMode mode) {
    if (mode == MODE_BYTE) return 1;
    if (mode == MODE_WORD) return 2;
    if (mode == MODE_DWORD) return 4;
    return 4;
}

static CpuMode reg_default_mode(uint8_t idx) {
    if (idx == 0) return MODE_DWORD; // r0
    if (idx >= 0x01 && idx <= 0x07) return MODE_DWORD; // EX1-EX7
    if (idx >= 0x08 && idx <= 0x0E) return MODE_WORD;  // X1-X7
    if (idx >= 0x0F && idx <= 0x15) return MODE_BYTE;  // XL1-XL7
    if (idx == REG_FL) return MODE_BYTE;
    return MODE_DWORD;
}

static inline uint64_t get_reg_s(i80148_State* s, uint8_t idx) {
    if (idx >= REG_COUNT) return 0;
    if (idx >= 0x08 && idx <= 0x0E) return s->regs[idx - 0x07] & 0xFFFF;
    if (idx >= 0x0F && idx <= 0x15) return s->regs[idx - 0x0E] & 0xFF;
    return s->regs[idx] & MODE_MASKS[reg_default_mode(idx)];
}

static inline void set_reg_s(i80148_State* s, uint8_t idx, uint64_t val) {
    if (idx >= REG_COUNT) return;
    if (idx >= 0x08 && idx <= 0x0E) {
        uint8_t base = idx - 0x07;
        s->regs[base] = (s->regs[base] & ~0xFFFFULL) | (val & 0xFFFF);
        return;
    }
    if (idx >= 0x0F && idx <= 0x15) {
        uint8_t base = idx - 0x0E;
        s->regs[base] = (s->regs[base] & ~0xFFULL) | (val & 0xFF);
        return;
    }
    CpuMode mode = reg_default_mode(idx);
    s->regs[idx] = val & MODE_MASKS[mode];
}

void cpu_set_reg_i80148(Cpu* cpu, uint8_t idx, uint64_t val) {
    set_reg_s(state(cpu), idx, val);
}

uint64_t cpu_get_reg_i80148(Cpu* cpu, uint8_t idx) {
    return get_reg_s(state(cpu), idx);
}

// VRAM window helpers. The CPU sees VRAM through a 64 KB window; the page is
// selected by BANK (0x00020007), with 0 meaning "follow TERM_BUFFER".
//
// Number of 64 KB pages in VRAM (0 when VRAM is absent).
static inline uint32_t vram_bank_count(Cpu* cpu) {
    if (!cpu || cpu->vram_size == 0) return 0;
    return (uint32_t)(cpu->vram_size / VRAM_WINDOW_SIZE);
}

// Raw BANK register value (0x00020007). Stored in normal RAM, like other
// simple MMIO latches, so it survives machine state save/load for free.
static inline uint8_t vram_bank_raw(Cpu* cpu) {
    if (!cpu || !cpu->mem || VRAM_BANK_REG_I80148 >= cpu->mem_size) return 0;
    return cpu->mem[VRAM_BANK_REG_I80148];
}

// Base offset of the CPU's 64 KB VRAM window.
// BANK = 0 keeps the legacy behaviour: the window follows TERM_BUFFER, so
// software that pages VRAM by moving TERM_BUFFER keeps working. BANK = N > 0
// selects page N explicitly, which lets the CPU write the whole 512 KB
// without moving the displayed image.
static inline uint32_t vram_window_base(Cpu* cpu) {
    if (!cpu || cpu->vram_size == 0) return 0;

    uint32_t pages = vram_bank_count(cpu);
    uint32_t bank = pages ? (uint32_t)(vram_bank_raw(cpu) % pages) : 0;
    if (bank == 0) {
        return (uint32_t)((uint64_t)cpu->term_buffer % cpu->vram_size);
    }
    return bank * VRAM_WINDOW_SIZE;
}

static inline uint32_t vram_window_translate(Cpu* cpu, uint32_t addr) {
    if (!cpu || cpu->vram_size == 0) return 0;

    uint64_t off = (uint64_t)vram_window_base(cpu) + (addr - VRAM_WINDOW_BASE);
    return (uint32_t)(off % cpu->vram_size);
}

static uint64_t cpu_read_vram(Cpu* cpu, uint32_t offset, int mode) {
    if (!cpu->vram || cpu->vram_size == 0) return 0;
    uint32_t size = cpu->vram_size;
    int bytes = mode_size(mode);
    uint32_t o = offset % size;
    uint64_t val = 0;
    for (int i = 0; i < bytes; i++) {
        val = (val << 8) | cpu->vram[o];
        if (++o == size) o = 0;
    }
    return val;
}

static void cpu_write_vram(Cpu* cpu, uint32_t offset, uint64_t val, int mode) {
    if (!cpu->vram || cpu->vram_size == 0) return;
    cpu->screen_dirty = true;
    uint32_t size = cpu->vram_size;
    int bytes = mode_size(mode);
    uint32_t o = offset % size;
    for (int i = 0; i < bytes; i++) {
        cpu->vram[o] = (uint8_t)(val >> ((bytes - 1 - i) * 8));
        if (++o == size) o = 0;
    }
}

static inline bool is_fast_ram(uint32_t addr, uint32_t bytes, uint32_t mem_size) {
    if (addr >= 0x00020000u && addr < 0x00020300u) return false;
    if (addr >= VRAM_WINDOW_BASE &&
        addr < VRAM_WINDOW_BASE + VRAM_WINDOW_SIZE) return false;
    if (addr > mem_size || bytes > mem_size - addr) return false;
    return true;
}

// Big-endian memory access
uint64_t cpu_read_mem_i80148(Cpu* cpu, uint32_t addr, int mode) {
    int bytes = mode_size(mode);
    if (is_fast_ram(addr, (uint32_t)bytes, cpu->mem_size)) {
        uint64_t val = 0;
        for (int i = 0; i < bytes; i++)
            val = (val << 8) | cpu->mem[addr + i];
        return val;
    }
    // VRAM window read (0x00050000..0x0005FFFF).
    if (addr >= VRAM_WINDOW_BASE && addr < VRAM_WINDOW_BASE + VRAM_WINDOW_SIZE) {
        uint32_t voff = vram_window_translate(cpu, addr);
        return cpu_read_vram(cpu, voff, mode);
    }

    if (addr == 0x0002000C) {
        return (uint32_t)cpu->mem_size & MODE_MASKS[mode];
    }
    if (addr == TERM_ATTR_ADDR_I80148) {
        return cpu->term_attr & MODE_MASKS[mode];
    }
    if (addr == TERM_RES_X_ADDR_I80148) {
        if (cpu->update_term_res) cpu->update_term_res(cpu);
        return cpu->term_res_x & MODE_MASKS[mode];
    }
    if (addr == TERM_RES_Y_ADDR_I80148) {
        if (cpu->update_term_res) cpu->update_term_res(cpu);
        return cpu->term_res_y & MODE_MASKS[mode];
    }
    if (addr == TERM_POS_X_ADDR_I80148) {
        return cpu->term_pos_x & MODE_MASKS[mode];
    }
    if (addr == TERM_POS_Y_ADDR_I80148) {
        return cpu->term_pos_y & MODE_MASKS[mode];
    }
    if (addr == TERM_BUFFER_ADDR_I80148) {
        return cpu->term_buffer & MODE_MASKS[mode];
    }
    if (addr == VRAM_BANK_REG_I80148) {
        return vram_bank_raw(cpu) & MODE_MASKS[mode];
    }
    // Video card registers: CHARMAP_BASE, VIDEO_STATUS, CHAR_RES. They belong
    // to the active video card and are readable at any access width.
    if (addr == VC_CHARMAP_BASE_ADDR || addr == VC_STATUS_ADDR || addr == VC_CHAR_RES_ADDR) {
        uint32_t val = (addr == VC_CHARMAP_BASE_ADDR) ? cpu->vc_charmap_base
                     : (addr == VC_STATUS_ADDR)       ? cpu->vc_status
                     :                                  cpu->vc_char_res;
        return val & MODE_MASKS[mode];
    }
    if (addr == BIOS_ERROR_CODE_ADDR) {
        return cpu->bios_error_code & MODE_MASKS[mode];
    }
    if (mode == MODE_BYTE && addr == KBD_ASCII_ADDR_I80148) {
        return kbd_read_ascii((Cpu*)cpu);
    }
    if (mode == MODE_BYTE && addr == KBD_SCANCODE_ADDR_I80148) {
        return kbd_read_scancode((Cpu*)cpu);
    }
    if (mode == MODE_BYTE && addr == KBD_MODIFIER_ADDR_I80148) {
        return ((Cpu*)cpu)->kbd_modifiers;
    }
    // Mouse MMIO reads (0x20040..0x20053)
    if (mode == MODE_BYTE && input_is_mmio(addr)) {
        return input_read_byte(cpu, addr);
    }
    if (mode == MODE_DWORD && input_is_mmio(addr)) {
        return input_read_dword(cpu, addr);
    }
    // RTC MMIO reads (0x20020..0x2002F). Any access width is supported: the
    // byte map is assembled big-endian, so LOD.B/W/DW all return real data
    // instead of falling through to zeroed RAM.
    if (rtc_is_mmio(addr)) {
        if (mode == MODE_BYTE) return rtc_read_byte(addr);
        if (mode == MODE_WORD) return rtc_read_word(addr);
        return rtc_read_dword(addr);
    }
    // PIT MMIO reads (0x20030..0x2003F)
    if (mode == MODE_BYTE && pit_is_mmio(addr)) {
        return pit_read_byte(cpu, addr);
    }
    if (mode == MODE_DWORD && pit_is_mmio(addr)) {
        return pit_read_dword(cpu, addr);
    }
    // RNG MMIO reads (0x20080..0x20081)
    if (mode == MODE_BYTE && rng_is_mmio(addr)) {
        return rng_read_byte(cpu, addr);
    }
    if (mode == MODE_DWORD && addr == RNG_ADDR_RAND) {
        return rng_read_dword(cpu, addr);
    }
    // FPU MMIO reads (0x20090..0x200A0)
    if (mode == MODE_BYTE && fpu_is_mmio(addr)) {
        return fpu_read_byte(cpu, addr);
    }
    if (mode == MODE_DWORD && fpu_is_mmio(addr)) {
        return fpu_read_dword(cpu, addr);
    }
    // PSG MMIO reads (0x200B0..0x200BE)
    if (mode == MODE_BYTE && psg_is_mmio(addr)) {
        return psg_read_byte(cpu, addr);
    }
    if (mode == MODE_WORD && psg_is_mmio(addr)) {
        return psg_read_word(cpu, addr);
    }
    // Device class enumeration MMIO reads (0x20200..0x2023F).
    if (mode == MODE_BYTE && devclass_is_mmio(addr)) {
        return devclass_read_byte(cpu, addr);
    }

    // Disk controller reads (0x20110..0x2011F) take precedence over generic XPB.
    if (mode == MODE_DWORD && addr >= 0x00020110 && addr <= 0x0002011F) {
        return disk_read_dword((Cpu*)cpu, addr);
    }
    // DISK_DRIVE (0x20116) reads back the selected drive number at every
    // access width. DWORD goes through disk_read_dword above; BYTE/WORD must
    // be served here so LOD.B/LOD.W do not fall through to zeroed RAM.
    if (addr == 0x00020116 && (mode == MODE_BYTE || mode == MODE_WORD)) {
        return cpu->disk_current_drive;
    }
    if (mode == MODE_BYTE && addr == 0x0002011A) {
        return disk_read_byte((Cpu*)cpu);
    }
    // XPB device registers (slot 1 = system/disk for PC48)
    if (mode == MODE_DWORD && addr >= 0x00020100 && addr < 0x00020200) {
        uint32_t slot = (addr - 0x00020000) >> 8;
        uint32_t reg  = addr & 0xFF;
        if (slot == 1 && reg == 0x00) {
            // DEV_DATA: class=1 (storage), vendor=1 (system). Lowest byte is
            // disk presence flag: 0x01 if the currently selected drive has an
            // image inserted, 0x00 otherwise.
            DiskDrive* drive = &cpu->disk_drives[cpu->disk_current_drive];
            uint32_t present = (drive->image_path[0] != '\0') ? 0x01 : 0x00;
            return 0x00000100 | present;
        }
        return 0;
    }
    if (addr >= cpu->mem_size) return 0;
    uint64_t val = 0;
    for (int i = 0; i < bytes; i++) {
        uint32_t a = addr + i;
        if (a >= cpu->mem_size) break;
        val = (val << 8) | cpu->mem[a];
    }
    return val;
}

static void term_putchar(Cpu* cpu, char c);
static void term_clear(Cpu* cpu);
static void push(Cpu* cpu, uint64_t val);
static uint64_t pop(Cpu* cpu);

static void cpu_trigger_int(Cpu* cpu, uint8_t vector, uint32_t return_addr) {
    i80148_State* s = state(cpu);
    // Remember whether interrupts were enabled, so IRET can restore the exact
    // state instead of always turning them on.
    if (s->irq_saved_depth < (uint8_t)sizeof(s->irq_saved)) {
        s->irq_saved[s->irq_saved_depth++] = cpu->irq_enabled ? 1 : 0;
    }
    push(cpu, return_addr);
    cpu->irq_enabled = false;
    uint32_t vec_addr = (uint32_t)(s->regs[REG_IDTR] + ((uint32_t)vector << 2));
    s->regs[REG_IC] = cpu_read_mem_i80148(cpu, vec_addr, MODE_DWORD);
}

void cpu_write_mem_i80148(Cpu* cpu, uint32_t addr, uint64_t val, int mode) {
    int bytes = mode_size(mode);
    if (is_fast_ram(addr, (uint32_t)bytes, cpu->mem_size)) {
        for (int i = 0; i < bytes; i++)
            cpu->mem[addr + i] = (uint8_t)(val >> ((bytes - 1 - i) * 8));
        return;
    }
    // VRAM window write (0x00050000..0x0005FFFF).
    if (addr >= VRAM_WINDOW_BASE && addr < VRAM_WINDOW_BASE + VRAM_WINDOW_SIZE) {
        uint32_t voff = vram_window_translate(cpu, addr);
        cpu_write_vram(cpu, voff, val, mode);
        return;
    }

    // MMIO intercepts (ignore access size, like real hardware does)
    if (addr == TERM_OUT_ADDR_I80148) {
        term_putchar(cpu, (char)(val & 0xFF));
        return;
    }
    if (addr == TERM_COMMAND_ADDR_I80148) {
        uint8_t cmd = (uint8_t)(val & 0xFF);
        if (cmd == 0x01) {
            term_clear(cpu);
        } else if (cmd == 0x02) {
            cpu->term_cursor_visible = true;
            cpu->screen_dirty = true;
        } else if (cmd == 0x03) {
            cpu->term_cursor_visible = false;
            cpu->screen_dirty = true;
        } else if (cmd == 0x04) {
            cpu->term_scroll_enabled = true;
        } else if (cmd == 0x05) {
            cpu->term_scroll_enabled = false;
        }
        return;
    }
    if (addr == TERM_ATTR_ADDR_I80148) {
        cpu->term_attr = (uint32_t)(val & 0xFFFFFFFF);
        return;
    }
    if (addr == TERM_POS_X_ADDR_I80148) {
        uint32_t cols = cpu->term_res_x ? cpu->term_res_x : TERM_COLS_I80148;
        cpu->term_pos_x = (uint32_t)(val & 0xFFFFFFFF);
        if (cols > 0 && cpu->term_pos_x >= cols) cpu->term_pos_x = cols - 1;
        cpu->term_cursor_x = (uint8_t)(cpu->term_pos_x & 0xFF);
        cpu->screen_dirty = true;
        return;
    }
    if (addr == TERM_POS_Y_ADDR_I80148) {
        uint32_t rows = cpu->term_res_y ? cpu->term_res_y : TERM_ROWS_I80148;
        cpu->term_pos_y = (uint32_t)(val & 0xFFFFFFFF);
        if (rows > 0 && cpu->term_pos_y >= rows) cpu->term_pos_y = rows - 1;
        cpu->term_cursor_y = (uint8_t)(cpu->term_pos_y & 0xFF);
        cpu->screen_dirty = true;
        return;
    }
    if (addr == TERM_BUFFER_ADDR_I80148) {
        cpu->term_buffer = (uint32_t)(val & 0xFFFFFFFF);
        cpu->screen_dirty = true;
        return;
    }
    if (addr == VRAM_BANK_REG_I80148) {
        // VRAM window page. Access size is ignored (like other MMIO latches):
        // the register is 8-bit, so a dword store cannot clobber KBD_CTRL.
        uint32_t pages = vram_bank_count(cpu);
        uint32_t bank = (uint32_t)(val & 0xFF);
        if (pages) bank %= pages;
        if (addr < cpu->mem_size) cpu->mem[addr] = (uint8_t)bank;
        return;
    }
    if (addr == VC_MODE_ADDR_I80148) {
        if (addr < cpu->mem_size) {
            cpu->mem[addr] = (uint8_t)(val & 0xFF);
            cpu->screen_dirty = true;
            if (cpu->update_term_res) cpu->update_term_res(cpu);
        }
        return;
    }
    // CHARMAP_BASE is writable: a program may point the text renderer to its
    // own character map. VIDEO_STATUS and CHAR_RES are read-only.
    if (addr == VC_CHARMAP_BASE_ADDR) {
        cpu->vc_charmap_base = (uint32_t)(val & 0xFFFFFFFF);
        cpu->screen_dirty = true;
        return;
    }
    if (addr == VC_STATUS_ADDR || addr == VC_CHAR_RES_ADDR) {
        return;
    }
    if (addr == BIOS_ERROR_CODE_ADDR) {
        cpu->bios_error_code = (uint32_t)(val & 0xFFFFFFFF);
        return; 
    }
    // RTC MMIO writes (0x20020..0x2002F) are ignored for every access width:
    // the object must never be stored in normal RAM or clobber neighbouring
    // MMIO registers.
    if (rtc_is_mmio(addr)) {
        if (mode == MODE_BYTE) rtc_write_byte(addr, (uint8_t)(val & 0xFF));
        else if (mode == MODE_WORD) rtc_write_word(addr, (uint16_t)(val & 0xFFFF));
        else rtc_write_dword(addr, (uint32_t)(val & 0xFFFFFFFF));
        return;
    }
    if (mode == MODE_BYTE && pit_is_mmio(addr)) {
        pit_write_byte(cpu, addr, (uint8_t)(val & 0xFF));
        return;
    }
    if (mode == MODE_DWORD && pit_is_mmio(addr)) {
        pit_write_dword(cpu, addr, (uint32_t)(val & 0xFFFFFFFF));
        return;
    }
    // Mouse MMIO writes (0x20040..0x20053): MOUSE_X/Y are repositionable
    // (clamped to the current resolution), deltas/buttons are settable too.
    if (mode == MODE_BYTE && input_is_mmio(addr)) {
        input_write_byte(cpu, addr, (uint8_t)(val & 0xFF));
        return;
    }
    if (mode == MODE_DWORD && input_is_mmio(addr)) {
        input_write_dword(cpu, addr, (uint32_t)(val & 0xFFFFFFFF));
        return;
    }
    // RNG MMIO writes (0x20080..0x20081)
    if (mode == MODE_BYTE && rng_is_mmio(addr)) {
        rng_write_byte(cpu, addr, (uint8_t)(val & 0xFF));
        return;
    }
    if (mode == MODE_DWORD && rng_is_mmio(addr)) {
        rng_write_dword(cpu, addr, (uint32_t)(val & 0xFFFFFFFF));
        return;
    }
    // FPU MMIO writes (0x20090..0x200A0)
    if (mode == MODE_BYTE && fpu_is_mmio(addr)) {
        fpu_write_byte(cpu, addr, (uint8_t)(val & 0xFF));
        return;
    }
    if (mode == MODE_DWORD && fpu_is_mmio(addr)) {
        fpu_write_dword(cpu, addr, (uint32_t)(val & 0xFFFFFFFF));
        return;
    }
    // PSG MMIO writes (0x200B0..0x200BE)
    if (mode == MODE_BYTE && psg_is_mmio(addr)) {
        psg_write_byte(cpu, addr, (uint8_t)(val & 0xFF));
        return;
    }
    if (mode == MODE_WORD && psg_is_mmio(addr)) {
        psg_write_word(cpu, addr, (uint16_t)(val & 0xFFFF));
        return;
    }
    if (mode == MODE_DWORD && psg_is_mmio(addr)) {
        psg_write_word(cpu, addr, (uint16_t)((val >> 16) & 0xFFFF));
        psg_write_word(cpu, addr + 2, (uint16_t)(val & 0xFFFF));
        return;
    }
    if (mode == MODE_BYTE && devclass_is_mmio(addr)) {
        devclass_write_byte(cpu, addr, (uint8_t)(val & 0xFF));
        return;
    }

    if (mode == MODE_BYTE) {
        if (addr >= 0x00020110 && addr <= 0x0002011F) {
            disk_write_byte(cpu, addr, val & 0xFF);
            return;
        }
    }
    if (mode == MODE_DWORD && addr >= 0x00020110 && addr <= 0x0002011F) {
        disk_write_dword(cpu, addr, (uint32_t)(val & 0xFFFFFFFF));
        return;
    }

    if (addr >= cpu->mem_size) return;
    for (int i = 0; i < bytes; i++) {
        uint32_t a = addr + i;
        if (a >= cpu->mem_size) break;
        cpu->mem[a] = (val >> ((bytes - 1 - i) * 8)) & 0xFF;
    }
}

static inline uint32_t term_base_wrapped(Cpu* cpu) {
    if (!cpu->vram || cpu->vram_size == 0) return 0;
    return (uint32_t)((uint64_t)cpu->term_buffer % cpu->vram_size);
}

static inline uint32_t term_wrap(Cpu* cpu, uint32_t addr) {
    if (!cpu->vram || cpu->vram_size == 0) return 0;
    return addr % cpu->vram_size;
}

static inline uint32_t term_cell_addr(Cpu* cpu, uint32_t cell) {
    if (!cpu->vram || cpu->vram_size == 0) return 0;

    uint64_t a = (uint64_t)term_base_wrapped(cpu) + (uint64_t)cell * 2;
    return (uint32_t)(a % cpu->vram_size);
}

static void term_scroll(Cpu* cpu) {
    if (!cpu->vram || cpu->vram_size == 0) return;

    uint32_t cols = cpu->term_res_x ? cpu->term_res_x : TERM_COLS_I80148;
    uint32_t rows = cpu->term_res_y ? cpu->term_res_y : TERM_ROWS_I80148;
    if (cols == 0 || rows == 0) return;

    uint32_t size = cpu->vram_size;
    uint32_t base = (uint32_t)((uint64_t)cpu->term_buffer % size);

    for (uint32_t y = 0; y + 1 < rows; y++) {
        for (uint32_t x = 0; x < cols; x++) {
            uint32_t dst_cell = y * cols + x;
            uint32_t src_cell = (y + 1) * cols + x;

            uint64_t d64 = (uint64_t)base + (uint64_t)dst_cell * 2;
            uint64_t s64 = (uint64_t)base + (uint64_t)src_cell * 2;
            uint32_t dst = (d64 < size) ? (uint32_t)d64 : (uint32_t)(d64 % size);
            uint32_t src = (s64 < size) ? (uint32_t)s64 : (uint32_t)(s64 % size);

            cpu->vram[dst] = cpu->vram[src];
            uint32_t dst1 = dst + 1; if (dst1 >= size) dst1 = 0;
            uint32_t src1 = src + 1; if (src1 >= size) src1 = 0;
            cpu->vram[dst1] = cpu->vram[src1];
        }
    }

    uint8_t attr = (uint8_t)(cpu->term_attr & 0xFF);
    for (uint32_t x = 0; x < cols; x++) {
        uint32_t dst_cell = (rows - 1) * cols + x;
        uint64_t d64 = (uint64_t)base + (uint64_t)dst_cell * 2;
        uint32_t dst = (d64 < size) ? (uint32_t)d64 : (uint32_t)(d64 % size);
        cpu->vram[dst] = ' ';
        uint32_t dst1 = dst + 1; if (dst1 >= size) dst1 = 0;
        cpu->vram[dst1] = attr;
    }
}

static void term_clear(Cpu* cpu) {
    if (!cpu->vram || cpu->vram_size == 0) return;
    uint32_t cols = cpu->term_res_x ? cpu->term_res_x : TERM_COLS_I80148;
    uint32_t rows = cpu->term_res_y ? cpu->term_res_y : TERM_ROWS_I80148;
    if (cols == 0 || rows == 0) return;

    uint8_t attr = (uint8_t)(cpu->term_attr & 0xFF);
    uint32_t size = cpu->vram_size;
    uint32_t base = (uint32_t)((uint64_t)cpu->term_buffer % size);
    uint32_t total = cols * rows;

    for (uint32_t i = 0; i < total; i++) {
        uint64_t a64 = (uint64_t)base + (uint64_t)i * 2;
        uint32_t a = (a64 < size) ? (uint32_t)a64 : (uint32_t)(a64 % size);
        cpu->vram[a] = ' ';
        uint32_t a1 = a + 1;
        if (a1 >= size) a1 = 0;
        cpu->vram[a1] = attr;
    }

    cpu->term_cursor_x = 0;
    cpu->term_cursor_y = 0;
    cpu->term_pos_x = 0;
    cpu->term_pos_y = 0;
    cpu->screen_dirty = true;
}

static void term_putchar(Cpu* cpu, char c) {
    cpu->screen_dirty = true;

    if (!cpu->vram || cpu->vram_size == 0) return;

    uint32_t cols = cpu->term_res_x ? cpu->term_res_x : TERM_COLS_I80148;
    uint32_t rows = cpu->term_res_y ? cpu->term_res_y : TERM_ROWS_I80148;

    if (cols == 0 || rows == 0) return;

    // Defensive clamp: if TERM_RES changed (e.g. a switch to/from the 40x30
    // mode 0x10) without the cursor being resynchronised, keep terminal output
    // inside the visible grid instead of writing to a wrong cell or dropping
    // the character because idx >= cols*rows.
    if (cpu->term_pos_x >= cols) cpu->term_pos_x = cols - 1;
    if (cpu->term_pos_y >= rows) cpu->term_pos_y = rows - 1;
    if (cpu->term_cursor_x >= cols) cpu->term_cursor_x = (uint8_t)(cols - 1);
    if (cpu->term_cursor_y >= rows) cpu->term_cursor_y = (uint8_t)(rows - 1);

    uint8_t attr = (uint8_t)(cpu->term_attr & 0xFF);

    if (c == '\n' || c == '\r') {
        cpu->term_cursor_x = 0;
        cpu->term_cursor_y++;
        cpu->term_pos_x = 0;
        cpu->term_pos_y++;

        if (cpu->term_cursor_y >= rows) {
            cpu->term_cursor_y = (uint8_t)(rows - 1);
            cpu->term_pos_y = rows - 1;

            if (cpu->term_scroll_enabled) {
                term_scroll(cpu);
            }
        }

        return;
    }

    if (c == '\b') {
        if (cpu->term_cursor_x > 0) cpu->term_cursor_x--;
        if (cpu->term_pos_x > 0) cpu->term_pos_x--;
        return;
    }

    uint32_t idx = cpu->term_cursor_y * cols + cpu->term_cursor_x;

    if (idx < cols * rows) {
        uint32_t size = cpu->vram_size;
        uint32_t base = (uint32_t)((uint64_t)cpu->term_buffer % size);
        uint64_t a64 = (uint64_t)base + (uint64_t)idx * 2;
        uint32_t a = (a64 < size) ? (uint32_t)a64 : (uint32_t)(a64 % size);

        cpu->vram[a] = (uint8_t)c;
        uint32_t a1 = a + 1;
        if (a1 >= size) a1 = 0;
        cpu->vram[a1] = attr;
    }

    cpu->term_cursor_x++;
    cpu->term_pos_x++;

    if (cpu->term_cursor_x >= cols) {
        cpu->term_cursor_x = 0;
        cpu->term_cursor_y++;
        cpu->term_pos_x = 0;
        cpu->term_pos_y++;

        if (cpu->term_cursor_y >= rows) {
            cpu->term_cursor_y = (uint8_t)(rows - 1);
            cpu->term_pos_y = rows - 1;

            if (cpu->term_scroll_enabled) {
                term_scroll(cpu);
            }
        }
    }
}

// Disk controller provided by emulator/src/system/disk.c

// ==================== FILE LOADING ====================

int cpu_load_bin_i80148(Cpu* cpu, const char* filename, uint32_t load_addr) {
    FILE* f = fopen(filename, "rb");
    if (!f) {
        printf("[ERR] Cannot open file: %s\n", filename);
        return -1;
    }
    fseek(f, 0, SEEK_END);
    long fsize = ftell(f);
    fseek(f, 0, SEEK_SET);
    if (load_addr + fsize > cpu->mem_size) {
        printf("[ERR] File too large\n");
        fclose(f);
        return -1;
    }
    fread(&cpu->mem[load_addr], 1, fsize, f);
    fclose(f);
    printf("[INFO] Loaded %ld bytes to 0x%08X\n", fsize, load_addr);
    return 0;
}

static uint64_t parse_hex_token(const char* s, int* out_digits) {
    uint64_t val = 0;
    int digits = 0;
    while (*s) {
        char c = *s++;
        int n = -1;
        if (c >= '0' && c <= '9') n = c - '0';
        else if (c >= 'a' && c <= 'f') n = c - 'a' + 10;
        else if (c >= 'A' && c <= 'F') n = c - 'A' + 10;
        else break;
        val = (val << 4) | (uint64_t)n;
        digits++;
        if (digits >= 16) break;
    }
    *out_digits = digits;
    return val;
}

int cpu_load_hex_i80148(Cpu* cpu, const char* filename, uint32_t base_addr) {
    FILE* f = fopen(filename, "r");
    if (!f) {
        printf("[ERR] Cannot open file: %s\n", filename);
        return -1;
    }
    char line[1024];
    if (!fgets(line, sizeof(line), f)) { fclose(f); return -1; }
    bool is_logisim = (strncmp(line, "v2.0", 4) == 0);
    if (!is_logisim) fseek(f, 0, SEEK_SET);

    uint32_t addr = base_addr;
    int total_bytes = 0;
    while (fgets(line, sizeof(line), f)) {
        line[strcspn(line, "\r\n")] = 0;
        if (line[0] == 0) continue;
        if (!is_logisim && (line[0] == '#' || line[0] == '/')) continue;

        char* p = line;
        while (*p) {
            while (*p && isspace((unsigned char)*p)) p++;
            if (!*p) break;
            if (*p == '#' || *p == '/') break; // comment until end of line

            char* end = p;
            while (*end && !isspace((unsigned char)*end) && *end != '#' && *end != '/') end++;

            char token[128];
            size_t tok_len = (size_t)(end - p);
            if (tok_len >= sizeof(token)) tok_len = sizeof(token) - 1;
            memcpy(token, p, tok_len);
            token[tok_len] = '\0';
            p = end;

            // Logisim supports value*count (e.g. 0*10 or 00000000*4)
            char* star = strchr(token, '*');
            uint64_t val = 0;
            int digits = 0;
            int repeat = 1;
            if (star) {
                *star = '\0';
                val = parse_hex_token(token, &digits);
                repeat = atoi(star + 1);
                if (repeat < 1) repeat = 1;
            } else {
                val = parse_hex_token(token, &digits);
            }
            if (digits == 0) continue;

            // Determine how many bytes this token represents.
            // For Logisim hex each token is one memory word, so width comes from digit count.
            // For plain hex we do the same: a token like DEADBEEF becomes 4 bytes.
            int byte_len = (digits + 1) / 2;
            if (byte_len < 1) byte_len = 1;

            for (int r = 0; r < repeat; r++) {
                for (int i = byte_len - 1; i >= 0; i--) {
                    uint8_t b = (uint8_t)((val >> (i * 8)) & 0xFF);
                    if (addr < cpu->mem_size) {
                        cpu->mem[addr++] = b;
                        total_bytes++;
                    }
                }
            }
        }
    }
    fclose(f);
    printf("[INFO] Loaded %d bytes from hex '%s' to 0x%08X\n", total_bytes, filename, base_addr);
    return 0;
}

int cpu_load_file_i80148(Cpu* cpu, const char* filename, uint32_t load_addr) {
    const char* ext = strrchr(filename, '.');
    if (ext && (strcasecmp(ext, ".hex") == 0)) {
        return cpu_load_hex_i80148(cpu, filename, load_addr);
    }
    return cpu_load_bin_i80148(cpu, filename, load_addr);
}

// ==================== FLAG LOGIC ====================

static void update_flags(Cpu* cpu, uint64_t res, uint64_t a, uint64_t b, uint8_t mask, CpuMode mode, bool is_sub, bool is_signed) {
    i80148_State* s = state(cpu); 
    uint64_t* fl = &s->regs[REG_FL];
    int bits = mode_size(mode) * 8;
    uint64_t sign_bit = (bits < 64) ? (1ULL << (bits - 1)) : 0;

    if (mask & FLAG_Z) {
        *fl = (*fl & ~FLAG_Z) | ((res == 0) ? FLAG_Z : 0);
    }
    if (mask & FLAG_S) {
        if (bits < 64) {
            *fl = (*fl & ~FLAG_S) | ((res & sign_bit) ? FLAG_S : 0);
        } else {
            *fl = (*fl & ~FLAG_S) | ((res & (1ULL<<63)) ? FLAG_S : 0);
        }
    }

    if (is_sub) {
        if (is_signed) {
            int64_t sa = (int64_t)(a << (64 - bits)) >> (64 - bits);
            int64_t sb = (int64_t)(b << (64 - bits)) >> (64 - bits);
            if (mask & FLAG_B) *fl = (*fl & ~FLAG_B) | ((sa < sb) ? FLAG_B : 0);
            if (mask & FLAG_C) *fl = (*fl & ~FLAG_C) | (((uint64_t)sa < (uint64_t)sb) ? FLAG_C : 0);
        } else {
            if (mask & FLAG_B) *fl = (*fl & ~FLAG_B) | ((a < b) ? FLAG_B : 0);
            if (mask & FLAG_C) *fl = (*fl & ~FLAG_C) | ((a < b) ? FLAG_C : 0);
        }
    } else {
        if (mask & FLAG_C) {
            uint64_t max = (bits < 64) ? ((1ULL << bits) - 1) : 0xFFFFFFFFFFFFFFFFULL;
            *fl = (*fl & ~FLAG_C) | (((a + b) > max) ? FLAG_C : 0);
        }
    }

    if (mask & FLAG_O) {
        // Overflow for signed arithmetic
        if (bits < 64) {
            int64_t sa = (int64_t)(a << (64 - bits)) >> (64 - bits);
            int64_t sb = (int64_t)(b << (64 - bits)) >> (64 - bits);
            int64_t sr = (int64_t)(res << (64 - bits)) >> (64 - bits);
            bool ov = ((sa >= 0 && sb >= 0 && sr < 0) || (sa < 0 && sb < 0 && sr >= 0));
            if (is_sub) {
                ov = ((sa >= 0 && sb < 0 && sr < 0) || (sa < 0 && sb >= 0 && sr >= 0));
            }
            *fl = (*fl & ~FLAG_O) | (ov ? FLAG_O : 0);
        }
    }

    if (is_signed) {
        int64_t sa = (int64_t)(a << (64 - bits)) >> (64 - bits);
        int64_t sb = (int64_t)(b << (64 - bits)) >> (64 - bits);
        if (mask & FLAG_G) *fl = (*fl & ~FLAG_G) | ((sa > sb) ? FLAG_G : 0);
        if (mask & FLAG_E) *fl = (*fl & ~FLAG_E) | ((sa == sb) ? FLAG_E : 0);
        if (mask & FLAG_L) *fl = (*fl & ~FLAG_L) | ((sa < sb) ? FLAG_L : 0);
    } else {
        if (mask & FLAG_G) *fl = (*fl & ~FLAG_G) | ((a > b) ? FLAG_G : 0);
        if (mask & FLAG_E) *fl = (*fl & ~FLAG_E) | ((a == b) ? FLAG_E : 0);
        if (mask & FLAG_L) *fl = (*fl & ~FLAG_L) | ((a < b) ? FLAG_L : 0);
    }
}

bool cpu_check_cond_i80148(Cpu* cpu, uint8_t cond) {
    i80148_State* s = state(cpu); 
    uint64_t fl = s->regs[REG_FL];
    switch (cond) {
        case COND_UNC: return true;
        case COND_CF:  return (fl & FLAG_C) != 0;
        case COND_BF:  return (fl & FLAG_B) != 0;
        case COND_SF:  return (fl & FLAG_S) != 0;
        case COND_OF:  return (fl & FLAG_O) != 0;
        case COND_ZF:  return (fl & FLAG_Z) != 0;
        case COND_NZ:  return (fl & FLAG_Z) == 0;
        case COND_GR:  return (fl & FLAG_G) != 0;
        case COND_GE:  return (fl & FLAG_G) != 0 || (fl & FLAG_E) != 0;
        case COND_LS:  return (fl & FLAG_L) != 0;
        case COND_LE:  return (fl & FLAG_L) != 0 || (fl & FLAG_E) != 0;
        case COND_EQ:  return (fl & FLAG_E) != 0;
        case COND_NE:  return (fl & FLAG_E) == 0;
        default: return false;
    }
}

// ==================== STACK HELPERS ====================

static void push(Cpu* cpu, uint64_t val) {
    i80148_State* s = state(cpu); 
    uint32_t sp = (uint32_t)s->regs[REG_SP];
    sp += 4;
    s->regs[REG_SP] = sp;
    cpu_write_mem_i80148(cpu, sp, val & 0xFFFFFFFF, MODE_DWORD);
}

static uint64_t pop(Cpu* cpu) {
    i80148_State* s = state(cpu); 
    uint32_t sp = (uint32_t)s->regs[REG_SP];
    uint64_t val = cpu_read_mem_i80148(cpu, sp, MODE_DWORD);
    s->regs[REG_SP] = sp - 4;
    return val;
}

// ==================== INSTRUCTION DECODE & EXECUTE ====================

int cpu_step_i80148(Cpu* cpu) {
    if (cpu->halted) return -1;

    i80148_State* s = state(cpu);
    if (cpu->irq_enabled) {
        int irq_vector = input_service_irq(cpu);
        if (irq_vector < 0) {
            irq_vector = pit_service_irq(cpu);
        }
        if (irq_vector >= 0) {
            cpu_trigger_int(cpu, (uint8_t)irq_vector, (uint32_t)s->regs[REG_IC]);
            return 1;
        }
    }

    uint32_t ic = (uint32_t)s->regs[REG_IC];
    if (ic >= cpu->mem_size) { cpu->halted = true; return 0; }

    uint8_t op = cpu->mem[ic++];
    uint8_t sf = 0;
    int has_sf = (op >= 0x03 && op <= 0x0A) || op == 0x19 || op == 0x1A || op == 0x1B ||
                 op == 0x1C || op == 0x1D || op == 0x21 || op == 0x22 || op == 0x23 ||
                 op == 0x29 || op == 0x2A;
    if (has_sf) sf = cpu->mem[ic++];

    uint8_t rd = 0, rs = 0;
    uint32_t imm32 = 0;
    uint8_t cond = 0;
    int len = has_sf ? 2 : 1;

    // Mode from suffix or register lookup
    CpuMode mode;
    if (has_sf) {
        bool is_a_family = (op == 0x03 || op == 0x04 || op == 0x05 || op == 0x06 || op == 0x07 ||
                            op == 0x08 || op == 0x09 || op == 0x0A || op == 0x19 || op == 0x1A ||
                            op == 0x1B || op == 0x1C || op == 0x1D || op == 0x29 || op == 0x2A);
        bool is_d_family = (op == 0x21);

        if (sf == 0x00 && (is_a_family || is_d_family)) {
            // A0/D0 register-register: use register lookup table
            mode = MODE_REG;
        } else if (is_a_family || is_d_family) {
            // A1/A2/A3 / D1B/D1W/D1DW: sf encodes immediate size
            switch (sf & 0x03) {
                case 0x01: mode = MODE_BYTE; break;
                case 0x02: mode = MODE_WORD; break;
                case 0x03: mode = MODE_DWORD; break;
                default:   mode = MODE_DWORD; break;
            }
        } else {
            mode = (sf & 0x03);
            if (mode == 3) mode = MODE_DWORD;
        }
    } else {
        mode = MODE_DWORD;
    }

    // Decode operands
    switch (op) {
        case 0x00: case 0x01: case 0x02: case 0x13: case 0x26: case 0x27: case 0x28:
            // S0 instructions: NOP, HALT, WAIT, RET, IRET, CLI, STI
            break;

        case 0x0B: case 0x0C: case 0x0D: // S3: NOT, INC, DEC
        case 0x0E: case 0x0F:            // S2/S1: PUSH, POP
        case 0x11:                       // S2: CALLR
            rd = cpu->mem[ic++]; len++;
            break;

        case 0x25: // INT S4
            rd = cpu->mem[ic++]; len++;
            break;

        case 0x10: case 0x12: // CALL, CLABS S6
            imm32 = (cpu->mem[ic] << 24) | (cpu->mem[ic+1] << 16) | (cpu->mem[ic+2] << 8) | cpu->mem[ic+3];
            ic += 4; len += 4;
            break;

        case 0x14: case 0x15: case 0x16: case 0x17: case 0x18: // H0 shifts
            rd = cpu->mem[ic++];
            imm32 = cpu->mem[ic++];
            len += 2;
            break;

        case 0x03: case 0x04: case 0x05: case 0x06: case 0x07: case 0x08:
        case 0x09: case 0x0A: case 0x19: case 0x1A: case 0x1B: case 0x1C: case 0x1D:
        case 0x29: case 0x2A: // A-family
            rd = cpu->mem[ic++]; len++;
            if (sf == 0x00) {
                rs = cpu->mem[ic++]; len++;
            } else {
                int imm_bytes = ((sf & 0x03) == 1) ? 1 : (((sf & 0x03) == 2) ? 2 : 4);
                imm32 = 0;
                for (int i = 0; i < imm_bytes; i++) {
                    imm32 = (imm32 << 8) | cpu->mem[ic++];
                }
                len += imm_bytes;
            }
            break;

        case 0x21: // COPY / LDI
            rd = cpu->mem[ic++]; len++;
            if (sf == 0x00) {
                rs = cpu->mem[ic++]; len++;
            } else {
                int imm_bytes = ((sf & 0x03) == 1) ? 1 : (((sf & 0x03) == 2) ? 2 : 4);
                imm32 = 0;
                for (int i = 0; i < imm_bytes; i++) {
                    imm32 = (imm32 << 8) | cpu->mem[ic++];
                }
                len += imm_bytes;
            }
            break;

        case 0x1E: case 0x20: // JMP, JMA J0
            cond = cpu->mem[ic++]; len++;
            imm32 = (cpu->mem[ic] << 24) | (cpu->mem[ic+1] << 16) | (cpu->mem[ic+2] << 8) | cpu->mem[ic+3];
            ic += 4; len += 4;
            break;

        case 0x1F: // JMPR J1
            cond = cpu->mem[ic++]; len++;
            rs = cpu->mem[ic++]; len++;
            break;

        case 0x22: case 0x23: { // STR / LOD
            rd = cpu->mem[ic++]; len++;
            // Map suffix to mem_mode 0..4 and operand size
            int mem_mode;
            int mode_size_bytes;
            if (sf < 0x05) { mem_mode = sf; mode_size_bytes = 1; }
            else if (sf < 0x0A) { mem_mode = sf - 0x05; mode_size_bytes = 2; }
            else { mem_mode = sf - 0x0A; mode_size_bytes = 4; }

            if (mode_size_bytes == 4) mode = MODE_DWORD;
            else if (mode_size_bytes == 2) mode = MODE_WORD;
            else mode = MODE_BYTE;

            uint8_t rb = 0, ra = 0;
            uint32_t addr = 0;
            uint8_t disp = 0;

            if (mem_mode == 0) { // F absolute
                addr = (cpu->mem[ic] << 24) | (cpu->mem[ic+1] << 16) | (cpu->mem[ic+2] << 8) | cpu->mem[ic+3];
                ic += 4; len += 4;
            } else if (mem_mode == 1) { // S: base:offset (two regs)
                rb = cpu->mem[ic++];
                ra = cpu->mem[ic++];
                len += 2;
                addr = (get_reg_s(s, rb) + get_reg_s(s, ra)) & 0xFFFFFFFF;
            } else if (mem_mode == 2) { // R: register indirect (one reg)
                rb = cpu->mem[ic++];
                len += 1;
                addr = get_reg_s(s, rb) & 0xFFFFFFFF;
            } else if (mem_mode == 3) { // SD: base:offset + disp
                rb = cpu->mem[ic++];
                ra = cpu->mem[ic++];
                disp = cpu->mem[ic++];
                len += 3;
                addr = (get_reg_s(s, rb) + get_reg_s(s, ra) + (int8_t)disp) & 0xFFFFFFFF;
            } else if (mem_mode == 4) { // RD: reg + disp
                rb = cpu->mem[ic++];
                disp = cpu->mem[ic++];
                len += 2;
                addr = (get_reg_s(s, rb) + (int8_t)disp) & 0xFFFFFFFF;
            }

            if (op == 0x22) { // STR
                uint64_t val = get_reg_s(s, rd);
                cpu_write_mem_i80148(cpu, addr, val, mode);
            } else { // LOD
                uint64_t val = cpu_read_mem_i80148(cpu, addr, mode);
                set_reg_s(s, rd, val);
            }
            s->regs[REG_IC] = ic;
            return len;
        }

        default:
            printf("[WARN] Unknown opcode 0x%02X at 0x%08X\n", op, (uint32_t)s->regs[REG_IC]);
            cpu->halted = true;
            return 0;
    }

    // Resolve REG lookup mode based on destination register
    if (mode == MODE_REG && rd < REG_COUNT) {
        mode = reg_default_mode(rd);
    }

    // Execute
    uint64_t a, b, res;
    uint8_t mask = 0;
    bool is_sub = false;

    switch (op) {
        case 0x00: // NOP
            break;
        case 0x01: // HALT
            cpu->halted = true;
            break;
        case 0x02: // WAIT
            // Halt until IRQ - for now just continue
            break;

        case 0x03: // ADD
        case 0x04: // ADC
        case 0x05: // SUB
        case 0x06: // SBB
        case 0x07: // MUL
        case 0x08: // IMUL
        case 0x09: // DIV
        case 0x0A: // IDIV
        case 0x19: // AND
        case 0x1A: // OR
        case 0x1B: // XOR
        case 0x1C: // CMP
        case 0x1D: // ICMP
        case 0x29: // REM
        case 0x2A: // IREM
            a = get_reg_s(s, rd);
            b = (sf == 0x00) ? get_reg_s(s, rs) : (imm32 & MODE_MASKS[mode]);
            res = 0;
            is_sub = false;
            mask = 0;

            switch (op) {
                case 0x03: res = a + b; mask = FLAG_Z | FLAG_O | FLAG_S | FLAG_C; break;
                case 0x04: res = a + b + ((s->regs[REG_FL] & FLAG_C) ? 1 : 0); mask = FLAG_Z | FLAG_O | FLAG_S | FLAG_C; break;
                case 0x05: res = a - b; mask = FLAG_Z | FLAG_O | FLAG_S | FLAG_B; is_sub = true; break;
                case 0x06: res = a - b - ((s->regs[REG_FL] & FLAG_B) ? 1 : 0); mask = FLAG_Z | FLAG_O | FLAG_S | FLAG_B; is_sub = true; break;
                case 0x07: res = a * b; mask = FLAG_Z | FLAG_O | FLAG_S; break;
                case 0x08: {
                    int64_t sa = (int64_t)(a << (64 - mode_size(mode)*8)) >> (64 - mode_size(mode)*8);
                    int64_t sb = (int64_t)(b << (64 - mode_size(mode)*8)) >> (64 - mode_size(mode)*8);
                    res = (uint64_t)(sa * sb);
                    mask = FLAG_Z | FLAG_O | FLAG_S;
                    break;
                }
                case 0x09: res = (b != 0) ? (a / b) : 0; mask = FLAG_Z | FLAG_O | FLAG_S; break;
                case 0x0A: {
                    int64_t sa = (int64_t)(a << (64 - mode_size(mode)*8)) >> (64 - mode_size(mode)*8);
                    int64_t sb = (int64_t)(b << (64 - mode_size(mode)*8)) >> (64 - mode_size(mode)*8);
                    res = (sb != 0) ? (uint64_t)(sa / sb) : 0;
                    mask = FLAG_Z | FLAG_O | FLAG_S;
                    break;
                }
                case 0x19: res = a & b; mask = FLAG_Z | FLAG_O | FLAG_S; break;
                case 0x1A: res = a | b; mask = FLAG_Z | FLAG_O | FLAG_S; break;
                case 0x1B: res = a ^ b; mask = FLAG_Z | FLAG_O | FLAG_S; break;
                case 0x1C:
                    res = a - b;
                    mask = FLAG_L | FLAG_E | FLAG_G | FLAG_Z | FLAG_O | FLAG_S | FLAG_B;
                    is_sub = true;
                    break;
                case 0x1D: {
                    int64_t sa = (int64_t)(a << (64 - mode_size(mode)*8)) >> (64 - mode_size(mode)*8);
                    int64_t sb = (int64_t)(b << (64 - mode_size(mode)*8)) >> (64 - mode_size(mode)*8);
                    res = (uint64_t)(sa - sb);
                    mask = FLAG_L | FLAG_E | FLAG_G | FLAG_Z | FLAG_O | FLAG_S | FLAG_B;
                    is_sub = true;
                    break;
                }
                case 0x29: res = (b != 0) ? a % b : 0; mask = FLAG_Z | FLAG_O | FLAG_S; break;
                case 0x2A: {
                    int64_t sa = (int64_t)(a << (64 - mode_size(mode)*8)) >> (64 - mode_size(mode)*8);
                    int64_t sb = (int64_t)(b << (64 - mode_size(mode)*8)) >> (64 - mode_size(mode)*8);
                    res = (sb != 0) ? (uint64_t)(sa % sb) : 0;
                    mask = FLAG_Z | FLAG_O | FLAG_S;
                    break;
                }
            }
            res &= MODE_MASKS[mode];
            if (op != 0x1C && op != 0x1D) {
                set_reg_s(s, rd, res);
            }
            bool is_signed = (op == 0x1D || op == 0x08 || op == 0x0A || op == 0x2A);
            update_flags(cpu, res, a, b, mask, mode, is_sub, is_signed);
            break;

        case 0x0B: // NOT
            a = get_reg_s(s, rd);
            res = (~a) & MODE_MASKS[mode];
            set_reg_s(s, rd, res);
            update_flags(cpu, res, a, 0, FLAG_Z | FLAG_O | FLAG_S, mode, false, false);
            break;
        case 0x0C: // INC
            a = get_reg_s(s, rd);
            res = (a + 1) & MODE_MASKS[mode];
            set_reg_s(s, rd, res);
            update_flags(cpu, res, a, 1, FLAG_Z | FLAG_O | FLAG_S | FLAG_C, mode, false, false);
            break;
        case 0x0D: // DEC
            a = get_reg_s(s, rd);
            res = (a - 1) & MODE_MASKS[mode];
            set_reg_s(s, rd, res);
            update_flags(cpu, res, a, 1, FLAG_Z | FLAG_O | FLAG_S | FLAG_B, mode, true, false);
            break;

        case 0x0E: // PUSH
            push(cpu, get_reg_s(s, rd));
            break;
        case 0x0F: // POP
            set_reg_s(s, rd, pop(cpu));
            break;

        case 0x10: { // CALL relative
            uint32_t ic_after = (uint32_t)s->regs[REG_IC] + 5;
            push(cpu, ic_after);
            s->regs[REG_IC] = (uint32_t)(ic_after + (int32_t)imm32);
            return len;
        }
        case 0x11: // CALLR
            push(cpu, (uint32_t)(s->regs[REG_IC] + 2));
            s->regs[REG_IC] = (uint32_t)get_reg_s(s, rd);
            return len;
        case 0x12: { // CLABS absolute
            uint32_t ic_after = (uint32_t)s->regs[REG_IC] + 5;
            push(cpu, ic_after);
            s->regs[REG_IC] = imm32;
            return len;
        }
        case 0x13: // RET
            s->regs[REG_IC] = (uint32_t)pop(cpu);
            return len;

        case 0x14: // LSL
        case 0x15: // LSR
        case 0x16: // ASR
        case 0x17: // ROL
        case 0x18: { // ROR
            a = get_reg_s(s, rd);
            int shift = imm32 & 0x3F;
            res = 0;
            int bits = mode_size(mode) * 8;
            uint64_t mask_val = MODE_MASKS[mode];
            switch (op) {
                case 0x14: res = (a << shift) & mask_val; break;
                case 0x15: res = (a >> shift) & mask_val; break;
                case 0x16: {
                    int64_t sa = (int64_t)(a << (64 - bits)) >> (64 - bits);
                    res = ((uint64_t)(sa >> shift)) & mask_val;
                    break;
                }
                case 0x17: res = ((a << shift) | (a >> ((bits - shift) % bits))) & mask_val; break;
                case 0x18: res = ((a >> shift) | (a << ((bits - shift) % bits))) & mask_val; break;
            }
            set_reg_s(s, rd, res);
            update_flags(cpu, res, a, shift, FLAG_Z | FLAG_O | FLAG_S, mode, false, false);
            break;
        }

        case 0x21: // COPY / LDI
            if (sf == 0x00) {
                set_reg_s(s, rd, get_reg_s(s, rs));
            } else {
                set_reg_s(s, rd, imm32 & MODE_MASKS[mode]);
            }
            break;

        case 0x1E: // JMP relative
            if (cpu_check_cond_i80148(cpu, cond)) {
                s->regs[REG_IC] = (uint32_t)((int32_t)(s->regs[REG_IC] + 6) + (int32_t)imm32);
                return len;
            }
            break;
        case 0x1F: // JMPR
            if (cpu_check_cond_i80148(cpu, cond)) {
                s->regs[REG_IC] = (uint32_t)get_reg_s(s, rs);
                return len;
            }
            break;
        case 0x20: // JMA absolute
            if (cpu_check_cond_i80148(cpu, cond)) {
                s->regs[REG_IC] = imm32;
                return len;
            }
            break;

        case 0x25: { // INT
            cpu_trigger_int(cpu, rd, ic);
            return len;
        }
        case 0x26: { // IRET
            i80148_State* s = state(cpu);
            s->regs[REG_IC] = (uint32_t)pop(cpu);
            if (s->irq_saved_depth > 0) {
                // Restore the state saved by INT/IRQ.
                cpu->irq_enabled = s->irq_saved[--s->irq_saved_depth] != 0;
            } else {
                // IRET without a matching interrupt: keep the legacy behavior.
                cpu->irq_enabled = true;
            }
            return len;
        }
        case 0x27: // CLI
            cpu->irq_enabled = false;
            break;
        case 0x28: // STI
            cpu->irq_enabled = true;
            break;
    }

    s->regs[REG_IC] = ic;
    return len;
}
// Backend vtable and registration data

static const char* const g_i80148_register_names[REG_COUNT_I80148] = {
    "R0",  "EX1", "EX2", "EX3", "EX4", "EX5", "EX6", "EX7",
    "X1",  "X2",  "X3",  "X4",  "X5",  "X6",  "X7",
    "XL1", "XL2", "XL3", "XL4", "XL5", "XL6", "XL7",
    "IC",  "FL",  "SP",  "BP",  "IX",  "IY",
    "A0",  "A1",  "A2",  "A3",  "A4",  "A5",  "A6",  "A7"
};

const CpuBackend g_cpu_backend_i80148 = {
    .name               = "i80148",
    .description        = "i80148 processor",
    .state_size         = sizeof(i80148_State),
    .init               = cpu_init_i80148,
    .reset              = cpu_reset_i80148,
    .step               = cpu_step_i80148,
    .load_file          = cpu_load_file_i80148,
    .get_reg            = cpu_get_reg_i80148,
    .set_reg            = cpu_set_reg_i80148,
    .read_mem           = cpu_read_mem_i80148,
    .write_mem          = cpu_write_mem_i80148,
    .check_cond         = cpu_check_cond_i80148,
    .feed_key           = NULL,  // handled by common cpu_feed_key
    .register_count     = REG_COUNT_I80148,
    .register_names     = g_i80148_register_names,
    .render_state       = i80148_render_state,
    .render_memory_buttons = NULL,
    .pc_register        = REG_IC,
    .fl_register        = REG_FL,
    .sp_register        = REG_SP,
    .term_command_addr  = TERM_COMMAND_ADDR_I80148,
    .term_attr_addr     = TERM_ATTR_ADDR_I80148,
    .term_res_x_addr    = TERM_RES_X_ADDR_I80148,
    .term_res_y_addr    = TERM_RES_Y_ADDR_I80148,
    .term_pos_x_addr    = TERM_POS_X_ADDR_I80148,
    .term_pos_y_addr    = TERM_POS_Y_ADDR_I80148,
    .term_buffer_addr   = TERM_BUFFER_ADDR_I80148,
    .mem_size_default   = 16 * 1024 * 1024,
    .vram_size_default  = VRAM_SIZE_DEFAULT_I80148,
    .vram_window_base   = VRAM_WINDOW_BASE,
    .vram_window_size   = VRAM_WINDOW_SIZE,
    .vbuffer_base       = VBUFFER_BASE_I80148,
    .vbuffer_cols       = TERM_COLS_I80148,
    .vbuffer_rows       = TERM_ROWS_I80148,
    .kbd_ascii_addr     = KBD_ASCII_ADDR_I80148,
    .user_ram_start     = USER_RAM_START_I80148,
};