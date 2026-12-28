// ------------------------------------------------------------------------------
//          screenshot.hpp - Window screenshots (issue #15)
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------
//
//  Both functions read the window back buffer, so call them after the frame is
//  drawn and before SDL_RenderPresent().
// ------------------------------------------------------------------------------

#pragma once

#include <cstddef>
#include <SDL_rect.h>

struct SDL_Renderer;

// Put the current window content on the clipboard as a bitmap image.
// Returns false and fills error on failure.
bool screenshot_copy_to_clipboard(SDL_Renderer* renderer, char* error,
                                  size_t error_size,
                                  const SDL_Rect* crop = nullptr);

// Save the current window content as a PNG file.
bool screenshot_save_png(SDL_Renderer* renderer, const char* path, char* error,
                         size_t error_size,
                         const SDL_Rect* crop = nullptr);
