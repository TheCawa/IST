// ------------------------------------------------------------------------------
//          rtc.c - Real-time clock implementation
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

#include "rtc.h"
#include <time.h>

static struct tm rtc_get_local_time(void) {
    time_t now = time(NULL);
    struct tm tm_info;
    localtime_s(&tm_info, &now);
    return tm_info;
}

static uint32_t rtc_get_unix_time(void) {
    return (uint32_t)time(NULL);
}

// RTC is a byte-addressed, big-endian MMIO window (i48 is big-endian):
//   0x20020 - seconds, ..., 0x20027 - century (one byte each)
//   0x20028..0x2002B - UNIX time, most significant byte first
// Reads of any width (byte/word/dword) are assembled from this byte map, so
// software can read a single register or several of them at once.
static uint8_t rtc_byte_from(uint32_t addr, const struct tm* tm_info, uint32_t unix_time) {
    switch (addr) {
        case RTC_ADDR_SECONDS: return (uint8_t)tm_info->tm_sec;
        case RTC_ADDR_MINUTES: return (uint8_t)tm_info->tm_min;
        case RTC_ADDR_HOURS:   return (uint8_t)tm_info->tm_hour;
        case RTC_ADDR_DAY:     return (uint8_t)tm_info->tm_mday;
        case RTC_ADDR_MONTH:   return (uint8_t)(tm_info->tm_mon + 1);
        case RTC_ADDR_YEAR:    return (uint8_t)(tm_info->tm_year % 100);
        case RTC_ADDR_WEEKDAY: return (uint8_t)tm_info->tm_wday;
        case RTC_ADDR_CENTURY: return (uint8_t)((1900 + tm_info->tm_year) / 100);
        case RTC_ADDR_UNIX_TIME + 0: return (uint8_t)(unix_time >> 24);
        case RTC_ADDR_UNIX_TIME + 1: return (uint8_t)(unix_time >> 16);
        case RTC_ADDR_UNIX_TIME + 2: return (uint8_t)(unix_time >> 8);
        case RTC_ADDR_UNIX_TIME + 3: return (uint8_t)unix_time;
        default: return 0;
    }
}

uint8_t rtc_read_byte(uint32_t addr) {
    struct tm tm_info = rtc_get_local_time();
    return rtc_byte_from(addr, &tm_info, rtc_get_unix_time());
}

uint16_t rtc_read_word(uint32_t addr) {
    struct tm tm_info = rtc_get_local_time();
    uint32_t unix_time = rtc_get_unix_time();
    return (uint16_t)(((uint16_t)rtc_byte_from(addr, &tm_info, unix_time) << 8) |
                      rtc_byte_from(addr + 1, &tm_info, unix_time));
}

uint32_t rtc_read_dword(uint32_t addr) {
    struct tm tm_info = rtc_get_local_time();
    uint32_t unix_time = rtc_get_unix_time();
    return ((uint32_t)rtc_byte_from(addr, &tm_info, unix_time) << 24) |
           ((uint32_t)rtc_byte_from(addr + 1, &tm_info, unix_time) << 16) |
           ((uint32_t)rtc_byte_from(addr + 2, &tm_info, unix_time) << 8) |
           (uint32_t)rtc_byte_from(addr + 3, &tm_info, unix_time);
}

void rtc_write_byte(uint32_t addr, uint8_t val) {
    (void)addr;
    (void)val;
    // RTC is read-only for now.
}

void rtc_write_word(uint32_t addr, uint16_t val) {
    (void)addr;
    (void)val;
    // RTC is read-only for now.
}

void rtc_write_dword(uint32_t addr, uint32_t val) {
    (void)addr;
    (void)val;
    // RTC is read-only for now.
}
