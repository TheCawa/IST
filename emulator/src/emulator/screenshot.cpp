// ------------------------------------------------------------------------------
//          screenshot.cpp - Window screenshots (issue #15)
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------
//
//  The picture is the whole window: emulated screen, title bar and panels. It
//  is copied to the clipboard as a DIB bitmap (the Windows clipboard format for
//  images) or saved as PNG with stb_image_write.
// ------------------------------------------------------------------------------

#include "screenshot.hpp"

#include <SDL.h>
#include <windows.h>

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>

namespace {

struct Capture {
    int width = 0;
    int height = 0;
    std::vector<unsigned char> argb;  // 32 bpp, top row first
    int pitch = 0;
};

bool capture_window(SDL_Renderer* renderer, Capture& out, const SDL_Rect* crop,
                    char* error, size_t error_size) {
    if (!renderer) {
        snprintf(error, error_size, "renderer is not available");
        return false;
    }

    int rw = 0, rh = 0;
    if (SDL_GetRendererOutputSize(renderer, &rw, &rh) != 0 || rw <= 0 || rh <= 0) {
        snprintf(error, error_size, "cannot read the window size: %s", SDL_GetError());
        return false;
    }

    SDL_Rect area{0, 0, rw, rh};
    if (crop && crop->w > 0 && crop->h > 0) {
        SDL_Rect r = *crop;
        if (r.x < 0) { r.w += r.x; r.x = 0; }
        if (r.y < 0) { r.h += r.y; r.y = 0; }
        if (r.x + r.w > rw) r.w = rw - r.x;
        if (r.y + r.h > rh) r.h = rh - r.y;
        if (r.w <= 0 || r.h <= 0) {
            snprintf(error, error_size, "invalid capture rectangle");
            return false;
        }
        area = r;
    }

    out.width  = area.w;
    out.height = area.h;
    out.pitch  = out.width * 4;
    out.argb.resize((size_t)out.pitch * (size_t)out.height);

    if (SDL_RenderReadPixels(renderer, &area, SDL_PIXELFORMAT_ARGB8888,
                             out.argb.data(), out.pitch) != 0) {
        snprintf(error, error_size, "cannot read the window pixels: %s", SDL_GetError());
        return false;
    }
    return true;
}

// ARGB (little endian: B, G, R, A) -> RGBA for the PNG encoder.
void argb_to_rgba(const Capture& cap, std::vector<unsigned char>& rgba) {
    rgba.resize((size_t)cap.width * (size_t)cap.height * 4u);
    for (int y = 0; y < cap.height; y++) {
        const unsigned char* src = cap.argb.data() + (size_t)y * (size_t)cap.pitch;
        unsigned char* dst = rgba.data() + (size_t)y * (size_t)cap.width * 4u;
        for (int x = 0; x < cap.width; x++) {
            dst[0] = src[2];
            dst[1] = src[1];
            dst[2] = src[0];
            dst[3] = 255;
            src += 4;
            dst += 4;
        }
    }
}

bool open_clipboard(void) {
    for (int attempt = 0; attempt < 5; attempt++) {
        if (OpenClipboard(nullptr)) return true;
        Sleep(10);
    }
    return false;
}

// --------------------------------------------------------------------------
//  Minimal PNG writer
//
//  The project has no image library, so the writer stores the rows with
//  uncompressed deflate blocks. The file is larger than a compressed PNG but
//  every PNG reader accepts it, and it needs no extra dependency.
// --------------------------------------------------------------------------
uint32_t crc32_update(uint32_t crc, const unsigned char* data, size_t len) {
    static uint32_t table[256];
    static bool table_ready = false;
    if (!table_ready) {
        for (uint32_t i = 0; i < 256; i++) {
            uint32_t c = i;
            for (int k = 0; k < 8; k++)
                c = (c & 1u) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            table[i] = c;
        }
        table_ready = true;
    }
    for (size_t i = 0; i < len; i++)
        crc = table[(crc ^ data[i]) & 0xFFu] ^ (crc >> 8);
    return crc;
}

void write_be32(std::vector<unsigned char>& out, uint32_t value) {
    out.push_back((unsigned char)(value >> 24));
    out.push_back((unsigned char)(value >> 16));
    out.push_back((unsigned char)(value >> 8));
    out.push_back((unsigned char)value);
}

void write_chunk(FILE* f, const char* type, const unsigned char* data,
                 size_t size) {
    std::vector<unsigned char> head;
    write_be32(head, (uint32_t)size);
    fwrite(head.data(), 1, head.size(), f);
    fwrite(type, 1, 4, f);
    if (size) fwrite(data, 1, size, f);

    uint32_t crc = crc32_update(0xFFFFFFFFu, (const unsigned char*)type, 4);
    if (size) crc = crc32_update(crc, data, size);
    crc ^= 0xFFFFFFFFu;
    std::vector<unsigned char> tail;
    write_be32(tail, crc);
    fwrite(tail.data(), 1, tail.size(), f);
}

bool write_png(const char* path, int width, int height,
               const std::vector<unsigned char>& rgba) {
    // Raw rows: one filter byte (0 = none) in front of every pixel row.
    const size_t row_bytes = (size_t)width * 4u;
    std::vector<unsigned char> raw;
    raw.reserve((row_bytes + 1u) * (size_t)height);
    for (int y = 0; y < height; y++) {
        raw.push_back(0);
        const unsigned char* row = rgba.data() + (size_t)y * row_bytes;
        raw.insert(raw.end(), row, row + row_bytes);
    }

    // zlib stream with stored (uncompressed) deflate blocks.
    std::vector<unsigned char> zlib;
    zlib.reserve(raw.size() + raw.size() / 65535u * 5u + 16u);
    zlib.push_back(0x78);  // CMF: deflate, 32K window
    zlib.push_back(0x01);  // FLG
    size_t offset = 0;
    while (offset < raw.size()) {
        size_t block = raw.size() - offset;
        if (block > 65535u) block = 65535u;
        bool last = (offset + block) >= raw.size();
        zlib.push_back((unsigned char)(last ? 1 : 0));
        zlib.push_back((unsigned char)(block & 0xFFu));
        zlib.push_back((unsigned char)(block >> 8));
        zlib.push_back((unsigned char)(~block & 0xFFu));
        zlib.push_back((unsigned char)((~block >> 8) & 0xFFu));
        zlib.insert(zlib.end(), raw.begin() + (std::ptrdiff_t)offset,
                    raw.begin() + (std::ptrdiff_t)(offset + block));
        offset += block;
    }
    uint32_t a = 1, b = 0;
    for (unsigned char byte : raw) {
        a = (a + byte) % 65521u;
        b = (b + a) % 65521u;
    }
    write_be32(zlib, (b << 16) | a);

    FILE* f = fopen(path, "wb");
    if (!f) return false;

    static const unsigned char signature[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
    fwrite(signature, 1, sizeof(signature), f);

    unsigned char ihdr[13];
    ihdr[0] = (unsigned char)(width >> 24);
    ihdr[1] = (unsigned char)(width >> 16);
    ihdr[2] = (unsigned char)(width >> 8);
    ihdr[3] = (unsigned char)width;
    ihdr[4] = (unsigned char)(height >> 24);
    ihdr[5] = (unsigned char)(height >> 16);
    ihdr[6] = (unsigned char)(height >> 8);
    ihdr[7] = (unsigned char)height;
    ihdr[8] = 8;   // bit depth
    ihdr[9] = 6;   // colour type: RGBA
    ihdr[10] = 0;  // deflate
    ihdr[11] = 0;  // filter method 0
    ihdr[12] = 0;  // no interlace
    write_chunk(f, "IHDR", ihdr, sizeof(ihdr));
    write_chunk(f, "IDAT", zlib.data(), zlib.size());
    write_chunk(f, "IEND", nullptr, 0);

    bool ok = (ferror(f) == 0);
    if (fclose(f) != 0) ok = false;
    return ok;
}

} // namespace

bool screenshot_copy_to_clipboard(SDL_Renderer* renderer, char* error,
                                  size_t error_size, const SDL_Rect* crop) {
    Capture cap;
    if (!capture_window(renderer, cap, crop, error, error_size)) return false;

    const size_t header_size = sizeof(BITMAPINFOHEADER);
    const size_t pixel_size = (size_t)cap.pitch * (size_t)cap.height;
    HGLOBAL mem = GlobalAlloc(GMEM_MOVEABLE, header_size + pixel_size);
    if (!mem) {
        snprintf(error, error_size, "not enough memory for the clipboard");
        return false;
    }

    unsigned char* mem_ptr = (unsigned char*)GlobalLock(mem);
    if (!mem_ptr) {
        GlobalFree(mem);
        snprintf(error, error_size, "cannot lock the clipboard memory");
        return false;
    }

    BITMAPINFOHEADER* bih = (BITMAPINFOHEADER*)mem_ptr;
    memset(bih, 0, header_size);
    bih->biSize = sizeof(BITMAPINFOHEADER);
    bih->biWidth = cap.width;
    bih->biHeight = cap.height;  // positive height: bottom-up rows
    bih->biPlanes = 1;
    bih->biBitCount = 32;
    bih->biCompression = BI_RGB;
    bih->biSizeImage = (DWORD)pixel_size;

    // DIB rows go bottom-up and BI_RGB ignores alpha, so set it to zero.
    unsigned char* dst = mem_ptr + header_size;
    for (int y = cap.height - 1; y >= 0; y--) {
        const unsigned char* src = cap.argb.data() + (size_t)y * (size_t)cap.pitch;
        for (int x = 0; x < cap.width; x++) {
            dst[0] = src[0];
            dst[1] = src[1];
            dst[2] = src[2];
            dst[3] = 0;
            src += 4;
            dst += 4;
        }
    }
    GlobalUnlock(mem);

    if (!open_clipboard()) {
        GlobalFree(mem);
        snprintf(error, error_size, "the clipboard is used by another program");
        return false;
    }
    EmptyClipboard();
    if (!SetClipboardData(CF_DIB, mem)) {
        CloseClipboard();
        GlobalFree(mem);
        snprintf(error, error_size, "cannot put the image on the clipboard");
        return false;
    }
    CloseClipboard();  // the clipboard owns mem now
    return true;
}

bool screenshot_save_png(SDL_Renderer* renderer, const char* path, char* error,
                         size_t error_size, const SDL_Rect* crop) {
    if (!path || !path[0]) {
        snprintf(error, error_size, "no file name");
        return false;
    }
    Capture cap;
    if (!capture_window(renderer, cap, crop, error, error_size)) return false;

    std::vector<unsigned char> rgba;
    argb_to_rgba(cap, rgba);

    if (!write_png(path, cap.width, cap.height, rgba)) {
        snprintf(error, error_size, "cannot write %s", path);
        return false;
    }
    return true;
}
